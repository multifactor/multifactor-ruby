# frozen_string_literal: true

require "json"
require "net/http"
require "securerandom"
require "uri"

module Multifactor
  # The API's address. Each call's path carries its version, `/v1/...`.
  DEFAULT_API_URL = "https://api.multifactor.com/v1"
  ERRORS_PAGE = "https://multifactor.com/docs/api/errors"

  # An answer from the API that is not a success: the API's code, its
  # sentence, and the code's entry on the errors page. 402 and
  # 429 add which limit, the count now, what is allowed, and when it starts
  # again; 429 also gives Retry-After.
  class Error < StandardError
    attr_reader :status, :code, :api_message, :docs_url, :limit, :used, :allowed, :resets_at, :retry_after, :body

    def initialize(status, body, retry_after = nil)
      @status = status
      @body = body
      @code = body["code"]
      @api_message = body["message"]
      @docs_url = body["docs_url"]
      @limit = body["limit"]
      @used = body["used"]
      @allowed = body["allowed"]
      @resets_at = body["resets_at"]
      @retry_after = retry_after
      super("#{@api_message} (#{@code}: #{@docs_url})")
    end
  end

  # The API could not be reached, or did not answer in time.
  class ConnectionError < StandardError; end

  # What was given is not a Multifactor API key. The message never repeats it.
  class InvalidApiKeyError < ArgumentError; end

  # An API key as the SDK holds it. Every call sends
  # `mf_<id>.<sent half>` and nothing more: the kept half never leaves the
  # developer's server, and a whole key is never sent.
  class ApiKey
    WHOLE = /\Amf_([a-z2-7]{12})\.([A-Za-z0-9_-]{43})\.([A-Za-z0-9_-]{43})\z/
    SENT = /\Amf_([a-z2-7]{12})\.([A-Za-z0-9_-]{43})\z/

    attr_reader :id, :sent

    def self.parse(value)
      key = value.to_s.strip
      if (whole = WHOLE.match(key))
        new(whole[1], "mf_#{whole[1]}.#{whole[2]}", whole[3])
      elsif (part = SENT.match(key))
        new(part[1], "mf_#{part[1]}.#{part[2]}", nil)
      else
        raise InvalidApiKeyError, "That is not a Multifactor API key. A key starts with mf_; copy it again from the console's API keys page."
      end
    end

    def initialize(id, sent, kept)
      @id = id
      @sent = sent
      @kept = kept
    end

    # Whether the SDK holds the whole key, which opens the app's secret.
    def kept_half?
      !@kept.nil?
    end

    # The half that is never sent, which opens the app's secret; nil when
    # the SDK was given only the sent part.
    attr_reader :kept

    def inspect
      "#<Multifactor::ApiKey mf_#{@id}.…>"
    end
    alias to_s inspect
  end

  # One page of a list call. Iterating it gives every item of
  # the list, page by page.
  class Page
    include Enumerable

    attr_reader :data, :next_cursor

    def initialize(body, fetch)
      @data = body["data"] || []
      @next_cursor = body["next_cursor"]
      @fetch = fetch
    end

    def next_page?
      !(@next_cursor.nil? || @next_cursor.empty?)
    end

    # The next page; raises when this is the last.
    def next_page
      raise StopIteration, "This is the last page." unless next_page?

      @fetch.call(@next_cursor)
    end

    def each(&block)
      return enum_for(:each) unless block

      page = self
      loop do
        page.data.each(&block)
        break unless page.next_page?

        page = page.next_page
      end
    end
  end

  # How every call reaches the API:
  # JSON over https://api.multifactor.com/v1 (or
  # MULTIFACTOR_API_URL), the key's sent half as a bearer token and never the
  # kept half, a retry key on every call that makes something, long lists a
  # page at a time, and one error shape.
  class ApiClient
    attr_reader :key, :base_url

    def self.segment(value)
      URI.encode_www_form_component(value.to_s).gsub("+", "%20")
    end

    # The address calls are made under: without a trailing `/` or `/v1`.
    def self.api_origin(address)
      address.to_s.sub(%r{/+\z}, "").sub(%r{/v1\z}, "")
    end

    def initialize(api_key: nil, base_url: nil, max_retries: 2, timeout: 60)
      given = api_key || env("MULTIFACTOR_API_KEY")
      raise InvalidApiKeyError, "No API key: pass api_key, or set MULTIFACTOR_API_KEY." if given.nil?

      @key = ApiKey.parse(given)
      @base_url = self.class.api_origin(base_url || env("MULTIFACTOR_API_URL") || DEFAULT_API_URL)
      @max_retries = max_retries
      @timeout = timeout
      @on_request = nil
    end

    # A block called with each request as it leaves (method, path, headers,
    # body): for the SDK's own test of what it sends.
    attr_writer :on_request

    def request(method, path, query: nil, body: nil, idempotent: false, idempotency_key: nil)
      text = send_call(method, path, query, body, idempotent, idempotency_key)
      text.nil? || text.empty? ? nil : JSON.parse(text)
    end

    def list(method, path, query: nil)
      fetch = lambda do |cursor|
        asked = (query || {}).dup
        asked["cursor"] = cursor unless cursor.nil?
        Page.new(request(method, path, query: asked), fetch)
      end
      fetch.call(nil)
    end

    private

    def env(name)
      value = ENV.fetch(name, nil)
      value.nil? || value.empty? ? nil : value
    end

    def send_call(method, path, query, body, idempotent, idempotency_key)
      retry_key = idempotent ? (idempotency_key || SecureRandom.uuid) : nil
      payload = body.nil? ? nil : JSON.generate(body)
      uri = URI("#{@base_url}#{path}")
      pairs = (query || {}).flat_map { |name, value| value.nil? ? [] : Array(value).map { |item| [name.to_s, item.to_s] } }
      uri.query = URI.encode_www_form(pairs) unless pairs.empty?
      # Safe to send again: a read, a removal, or a call with a retry key.
      safe = %w[GET DELETE].include?(method) || !retry_key.nil?
      attempt = 0
      loop do
        headers = {
          "Accept" => "application/json",
          "Authorization" => "Bearer #{@key.sent}",
          "User-Agent" => "multifactor-ruby/#{VERSION}"
        }
        headers["Content-Type"] = "application/json" unless payload.nil?
        headers["Idempotency-Key"] = retry_key unless retry_key.nil?
        @on_request&.call(method, uri.request_uri, headers, payload)
        begin
          response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: @timeout, read_timeout: @timeout) do |http|
            http.send_request(method, uri.request_uri, payload, headers)
          end
        rescue IOError, SystemCallError, Timeout::Error, SocketError, OpenSSL::SSL::SSLError => e
          if safe && attempt < @max_retries
            sleep(backoff(attempt))
            attempt += 1
            next
          end
          raise ConnectionError, "Could not reach the Multifactor API at #{@base_url}: #{e.message}"
        end
        status = response.code.to_i
        return response.body if status.between?(200, 299)

        error = error_from(status, response.body, response["retry-after"])
        wait = retry_wait(error, safe, attempt)
        raise error if wait.nil?

        sleep(wait)
        attempt += 1
      end
    end

    def error_from(status, text, retry_after)
      wait = retry_after && retry_after.match?(/\A\d+(\.\d+)?\z/) ? retry_after.to_f : nil
      parsed = begin
        JSON.parse(text.to_s)
      rescue JSON::ParserError
        nil
      end
      inner = parsed.is_a?(Hash) ? parsed["error"] : nil
      if inner.is_a?(Hash) && inner["code"].is_a?(String) && inner["message"].is_a?(String)
        inner = inner.merge("docs_url" => "#{ERRORS_PAGE}##{inner["code"]}") unless inner["docs_url"].is_a?(String)
        return Error.new(status, inner, wait)
      end
      # One IP address that calls too often is refused before the API, which can
      # then add no code.
      limited = status == 429
      code = limited ? "rate_limited" : "http_#{status}"
      docs_url = limited ? "#{ERRORS_PAGE}##{code}" : ERRORS_PAGE
      Error.new(status, { "code" => code, "message" => "The API answered #{status} without an error of its own.", "docs_url" => docs_url }, wait)
    end

    def retry_wait(error, safe, attempt)
      return nil if attempt >= @max_retries

      if error.status == 429
        # A refused call changed nothing, so it is always safe to send again,
        # when the wait is short enough to be worth it.
        wait = error.retry_after || backoff(attempt)
        return wait <= 60 ? wait : nil
      end
      return backoff(attempt) if safe && [502, 503, 504].include?(error.status)

      nil
    end

    def backoff(attempt)
      base = [8.0, 0.5 * (2**attempt)].min
      (base / 2) + (rand * base / 2)
    end
  end
end

# frozen_string_literal: true

require "json"
require "uri"

module Multifactor
  # Parallax's key cookie: `__Host-`, so Secure, Path=/, and no Domain;
  # HttpOnly; SameSite=Lax.
  SESSION_COOKIE = "__Host-plx-session-sync-key"

  # The header a tool that keeps no cookies sends.
  SESSION_HEADER = "x-multifactor-session-key"

  # Someone else opened the session first: the SDK ended it.
  class SessionClaimedError < StandardError
    attr_reader :session_id, :ip, :browser

    def initialize(session_id, ip, browser)
      @session_id = session_id
      @ip = ip
      @browser = browser
      super("Session #{session_id} was already claimed by #{browser} at #{ip}, so the SDK ended it. Start a new session.")
    end
  end

  # A started session: the session as the API answered it (a
  # hash, like every answer), and its key, which is not in the hash, so a log
  # of the session holds no key. The cookie a browser tool sets before it
  # opens the address, the one header a tool that keeps no cookies sends, and
  # the key a tool that can only open an address and type types on the
  # session's own key page. The address alone opens nothing. Ruby has
  # no official Playwright, so there is no attach here.
  class StartedSession
    attr_reader :session

    def initialize(session, key, sessions)
      @session = session
      @key = key
      @sessions = sessions
    end

    def [](name) = @session[name]
    def to_h = @session.dup
    def to_json(*args) = @session.to_json(*args)
    def id = @session["id"]
    def address = @session["address"]

    # The session's key, 64 hex: the cookie's value, the header's, and what a
    # tool types on the session's key page. Our API never saw it.
    attr_reader :key

    # The session's own host, from the address our API answered.
    def host
      uri = URI(address)
      uri.port == uri.default_port ? uri.host : "#{uri.host}:#{uri.port}"
    end

    def cookie
      { name: SESSION_COOKIE, value: @key, host: host, path: "/", secure: true, http_only: true, same_site: "Lax" }
    end

    # The one header a tool that keeps no cookies sends with every request.
    # It opens only a session started with mode "header".
    def header = { SESSION_HEADER => @key }

    # End the session now (ended_by_app). Also `session.end`, as in the other SDKs.
    def end_session = @sessions.end(id)
    define_method(:end) { end_session }

    # The session as the API has it now.
    def refresh = @sessions.get(id)

    # Ends the session and raises SessionClaimedError when the API says
    # someone claimed it: a browser tool calls it when the address refuses
    # its key.
    def end_if_claimed
      now = refresh
      claimed = now["claimed_by"]
      return nil if claimed.nil?

      end_session unless now["status"] == "ended"
      raise SessionClaimedError.new(id, claimed["ip"], claimed["browser"])
    end

    def inspect = "#<Multifactor::StartedSession #{@session.inspect}>"
  end

  # Checking a webhook in one call: Standard Webhooks 1.0.0,
  # the headers webhook-id, webhook-timestamp and webhook-signature, and the
  # endpoint's whsec_ secret. It refuses one more than five minutes old.
  module Webhooks
    # A delivery that is not ours, or not now: code is too_old, mismatch, or malformed.
    class VerificationError < StandardError
      attr_reader :code

      def initialize(code, message)
        @code = code
        super(message)
      end
    end

    module_function

    # Check a delivery, and give its event. `secrets`: the endpoint's, or
    # both while a roll's old one still signs.
    def verify(body, headers, *secrets, now: Time.now.to_i)
      header = lambda do |name|
        pair = headers.find { |key, _| key.to_s.downcase == name }
        raise VerificationError.new("malformed", "The delivery has no #{name} header.") if pair.nil?

        pair[1].to_s
      end
      begin
        Crypto.verify_webhook(secrets.flatten, header.call("webhook-id"), header.call("webhook-timestamp"), header.call("webhook-signature"), body, now)
      rescue Crypto::CryptoError => e
        raise VerificationError.new(e.code, e.message)
      end
      JSON.parse(body)
    rescue JSON::ParserError
      raise VerificationError.new("malformed", "The delivery's body is not an event.")
    end
  end
end

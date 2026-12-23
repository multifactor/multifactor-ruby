# frozen_string_literal: true

# The SDK against the real API, on the stack that
# sdks/test-stack.mjs boots: MULTIFACTOR_TEST_API_URL and
# MULTIFACTOR_TEST_API_KEY. No mocks: every request reaches the real API
# Worker and a real Postgres; the client's own hook records what each
# request carried, so the test can say no call ever sent the key's kept half.

require "json"
require "minitest/autorun"
require "securerandom"
require_relative "../lib/multifactor"

class ApiTest < Minitest::Test
  URL = ENV.fetch("MULTIFACTOR_TEST_API_URL", nil)
  KEY = ENV.fetch("MULTIFACTOR_TEST_API_KEY", nil)
  ACCOUNT = ENV.fetch("MULTIFACTOR_TEST_ACCOUNT", nil)
  ERRORS_PAGE = "https://multifactor.com/docs/api/errors"
  IDS = {
    "service_id" => "svc_#{"0" * 32}", "portal_id" => "prt_000000000000", "account_id" => "acc_000000000000",
    "session_id" => "ses_000000000000", "endpoint_id" => "we_000000000000", "event_id" => "evt_000000000000",
    "delivery_id" => "wd_000000000000"
  }.freeze

  def setup
    @sent = []
    need("MULTIFACTOR_TEST_API_URL", "MULTIFACTOR_TEST_API_KEY")
  end

  def set?(name) = !ENV.fetch(name, "").empty?

  # A skip, unless MULTIFACTOR_TEST_NO_SKIPS is set: then every test must run.
  def skip_because(message)
    flunk "#{message}: MULTIFACTOR_TEST_NO_SKIPS is set, so every test runs" if set?("MULTIFACTOR_TEST_NO_SKIPS")
    skip message
  end

  # The test stack's values (npm run sdks:test-stack). Its address and key
  # must be there in CI, where the job starts the stack. A value it gives only
  # once another part has landed (a connected account, the webhook inbox)
  # skips the test.
  def need(*names)
    missing = names.reject { |name| set?(name) }
    return if missing.empty?

    message = "needs #{missing.join(", ")} from the test stack (npm run sdks:test-stack)"
    flunk "#{message}: the job starts the stack" if set?("CI") && missing.intersect?(%w[MULTIFACTOR_TEST_API_URL MULTIFACTOR_TEST_API_KEY])
    skip_because(message)
  end

  # A call to a route this branch may not serve yet: not_implemented skips.
  def built(route)
    yield
  rescue Multifactor::Error => e
    raise unless e.code == "not_implemented"

    skip_because("#{route} answers not_implemented on this branch")
  end

  def client(key = KEY, max_retries: 0, base_url: URL)
    multifactor = Multifactor::Client.new(api_key: key, base_url: base_url, max_retries: max_retries)
    multifactor.api.on_request = ->(method, path, headers, body) { @sent << [method, path, headers, body] }
    multifactor
  end

  def assert_only_the_sent_part(key = KEY)
    parsed = Multifactor::ApiKey.parse(key)
    refute_empty @sent
    @sent.each do |(_, path, headers, body)|
      assert_equal "Bearer #{parsed.sent}", headers["Authorization"]
      refute_includes path, parsed.kept
      refute_includes body.to_s, parsed.kept
      headers.each_value { |value| refute_includes value, parsed.kept }
    end
  end

  def test_every_call_reaches_its_route_and_every_refusal_has_the_one_error_shape
    # The generated calls themselves: the client's own portals and sessions
    # fill what only a key with its app's secret can make.
    multifactor = Multifactor::Base.new(client.api)
    Multifactor::CALLS.each do |call|
      call[:invoke].call(multifactor, IDS)
    rescue Multifactor::Error => e
      refute_equal "There is no such call.", e.api_message, call[:operation_id]
      assert_equal "#{ERRORS_PAGE}##{e.code}", e.docs_url, call[:operation_id]
    end
    reached = @sent.map { |(method, path)| [method, path.split("?").first] }
    Multifactor::CALLS.each do |call|
      path = call[:route].gsub(/\{(\w+)\}/) { IDS[Regexp.last_match(1)] }
      assert_includes reached, [call[:http_method], path], call[:operation_id]
    end
    assert_only_the_sent_part
  end

  def test_a_list_comes_a_page_at_a_time
    multifactor = client
    # The stack's own catalog of services, which every page of one list reads.
    whole = multifactor.services.list(limit: 100).data.map { |service| service["id"] }
    assert_operator whole.size, :>=, 2, "the stack lists at least two services: two pages of one"
    first = multifactor.services.list(limit: 1)
    assert_equal 1, first.data.size
    assert first.next_page?
    ids = first.map { |service| service["id"] }
    assert_equal whole, ids.first(whole.size)
    assert_equal ids.uniq, ids
    assert_only_the_sent_part
  end

  def test_the_same_retry_key_gives_the_same_answer
    multifactor = client
    retry_key = SecureRandom.uuid
    body = { url: "https://retry-#{SecureRandom.hex(4)}.example.com/hooks" }
    first = built("POST /v1/webhook_endpoints") { multifactor.webhook_endpoints.create(body, idempotency_key: retry_key) }
    again = multifactor.webhook_endpoints.create(body, idempotency_key: retry_key)
    other = multifactor.webhook_endpoints.create(body)
    assert_equal first["id"], again["id"]
    refute_equal first["id"], other["id"]
    keys = @sent.select { |(method)| method == "POST" }.map { |(_, _, headers)| headers["Idempotency-Key"] }
    assert_equal [retry_key, retry_key], keys[0, 2]
    refute_includes [nil, retry_key], keys[2]
  ensure
    [first, other].compact.each { |endpoint| multifactor.webhook_endpoints.delete(endpoint["id"]) }
  end

  def test_an_unknown_id_is_an_error_with_the_apis_code_sentence_and_docs_link
    error = assert_raises(Multifactor::Error) { client.services.get(IDS["service_id"]) }
    assert_equal [404, "not_found"], [error.status, error.code]
    assert_equal "#{ERRORS_PAGE}#not_found", error.docs_url
    assert_includes error.message, "(not_found: #{ERRORS_PAGE}#not_found)"
  end

  def test_a_key_our_api_never_made_is_unauthorized
    half = -> { Multifactor::Crypto.to_base64url(SecureRandom.random_bytes(32)) }
    error = assert_raises(Multifactor::Error) { client("mf_#{Multifactor::Crypto.random_base32(12)}.#{half.call}.#{half.call}").services.list }
    assert_equal [401, "unauthorized"], [error.status, error.code]
  end

  def test_a_call_that_cloudflare_refuses_for_its_ip_address_is_rate_limited_too
    need("MULTIFACTOR_TEST_LIMITED_URL")
    error = assert_raises(Multifactor::Error) { client(base_url: ENV.fetch("MULTIFACTOR_TEST_LIMITED_URL")).services.list }
    assert_equal [429, "rate_limited"], [error.status, error.code]
    assert_equal "#{ERRORS_PAGE}#rate_limited", error.docs_url
    assert_equal 60, error.retry_after
  end

  def test_a_portal_is_made_with_its_halves_by_the_sdk_alone
    multifactor = client
    portal = built("POST /v1/portals") { multifactor.portals.create({ purpose: "connect", access: "read_only" }) }
    assert portal["id"].start_with?("prt_")
    assert_equal 43, portal["page_half"].length
    sent = JSON.parse(@sent.find { |(method, path)| method == "POST" && path == "/v1/portals" }[3])
    assert_empty %w[n api_half secret_version] - sent.keys
    refute sent.key?("page_half")
    multifactor.portals.cancel(portal["id"])
    assert_only_the_sent_part
  end

  def test_a_session_starts_from_the_sdk_alone
    need("MULTIFACTOR_TEST_ACCOUNT")
    # The start waits out the API's limit on new sessions a minute (5 per
    # account), as the SDK does by default (Retry-After): the job runs this
    # suite once per Ruby, back to back, on the stack's one account.
    multifactor = client(max_retries: 2)
    session = built("POST /v1/sessions") { multifactor.sessions.start({ account: ACCOUNT }) }
    assert session.id.start_with?("ses_")
    assert_equal 64, session.key.length
    assert_equal({ name: "__Host-plx-session-sync-key", value: session.key, host: session.host, path: "/", secure: true, http_only: true, same_site: "Lax" }, session.cookie)
    assert_equal({ "x-multifactor-session-key" => session.key }, session.header)
    refute_includes session.to_json, session.key
    @sent.each { |(_, _, _, body)| refute_includes body.to_s, session.key }
    assert_equal "ended", session.end["status"]
    assert_only_the_sent_part
  ensure
    # However the test ends, the session ends, so none is left running on the
    # stack's one account. Ending an ended session changes nothing.
    session&.end
  end

  def test_a_webhook_from_the_real_sender_is_accepted_and_refused_once_more_than_five_minutes_old
    need("MULTIFACTOR_TEST_WEBHOOK_URL", "MULTIFACTOR_TEST_WEBHOOK_INBOX")
    multifactor = client
    endpoint = built("POST /v1/webhook_endpoints") do
      multifactor.webhook_endpoints.create({ url: ENV.fetch("MULTIFACTOR_TEST_WEBHOOK_URL") })
    end
    delivery = multifactor.webhook_endpoints.test(endpoint["id"])
    found = nil
    60.times do
      items = JSON.parse(Net::HTTP.get(URI(ENV.fetch("MULTIFACTOR_TEST_WEBHOOK_INBOX"))))
      found = items.reverse.find { |item| item["body"].include?(delivery["event"]) }
      break if found

      sleep 1
    end
    refute_nil found, "the stack's sender delivered nothing"
    at = found["headers"].find { |name, _| name.casecmp?("webhook-timestamp") }[1].to_i
    event = Multifactor::Webhooks.verify(found["body"], found["headers"], endpoint["secret"], now: at + 1)
    assert_equal delivery["event"], event["id"]
    old = assert_raises(Multifactor::Webhooks::VerificationError) do
      Multifactor::Webhooks.verify(found["body"], found["headers"], endpoint["secret"], now: at + 301)
    end
    assert_equal "too_old", old.code
  ensure
    multifactor.webhook_endpoints.delete(endpoint["id"]) if endpoint
  end
end

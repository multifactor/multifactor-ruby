# frozen_string_literal: true

# Every case of the shared file, read from that file (never copied),
# through the SDK's own cryptography.

require "json"
require "minitest/autorun"
require_relative "../lib/multifactor"

class SharedCasesTest < Minitest::Test
  C = Multifactor::Crypto
  CASES = JSON.parse(File.read(File.expand_path("../../../packages/shared/lib/crypto/platform/cases.json", __dir__)))["cases"]
  GROUPS = %w[api_key authorization app_secret portal parallax_link session_link session_code start_token envelope confirm webhook encoding].freeze

  def test_every_group_has_a_check
    assert_equal GROUPS.sort, CASES.keys.sort
  end

  def outcome
    { "result" => yield }
  rescue C::CryptoError => e
    { "error" => e.code }
  end

  def expected(c) = c.key?("error") ? { "error" => c["error"] } : { "result" => c["result"] }
  def b64u(bytes) = C.to_base64url(bytes)
  def raw(text) = C.from_base64url(text)

  def check(group, c, index)
    i = c["input"]
    st = c["steps"]
    r = c["result"]
    case group
    when "api_key"
      key = C.format_api_key(i["key_id"], i["sent_half"], i["kept_half"])
      parsed = Multifactor::ApiKey.parse(key)
      assert_equal st["key"], key
      assert_equal st["length"], key.length
      assert_equal st["sent_part"], parsed.sent
      assert_equal st["authorization"], "Bearer #{parsed.sent}"
      assert_equal i["kept_half"], parsed.kept
      assert_equal r["sent_half_fingerprint"], C.fingerprint(i["sent_half"])
    when "authorization"
      credential = C.read_credential(i["header"])
      got = if credential.nil? then { "error" => "unauthorized" }
            elsif credential[:kind] == :whole then { "error" => "key_sent_whole", "result" => { "key_id" => credential[:key_id] } }
            else { "result" => { "key_id" => credential[:key_id], "sent_half" => credential[:sent] } }
            end
      want = expected(c)
      want["result"] = r if c.key?("error") && c.key?("result")
      assert_equal want, got
    when "app_secret", "envelope"
      if group == "app_secret" && index.zero?
        assert_equal r["lock"], C.lock_app_secret(i["app_id"], i["key_id"], i["kept_half"], raw(i["secret"]), raw(i["iv"]))
        assert_equal st["lock_key"], b64u(C.app_secret_lock_key(i["kept_half"], i["key_id"]))
        assert_equal st["associated_data"], C.app_secret_ad(i["app_id"], i["key_id"])
        assert_equal r["opened"], b64u(C.open_app_secret(i["app_id"], i["key_id"], i["kept_half"], r["lock"]))
      else
        assert_equal expected(c), outcome { b64u(C.open_app_secret(i["app_id"], i["key_id"], i["kept_half"], i["lock"])) }
      end
    when "portal"
      if index.zero?
        halves = C.portal_halves(raw(i["secret"]), i["n"])
        assert_equal [st["page_half"], st["api_half"]], [halves.page_half, halves.api_half]
        share_key = C.grant_wrap_key(i["grant_key"], i["grant_link_id"])
        assert_equal st["share_key"], b64u(share_key)
        assert_equal st["share_lock_key"], b64u(C.share_lock_key(halves))
        assert_equal st["session_code_key"], b64u(C.session_code_key(halves))
        assert_equal r["share_lock"], C.lock_share_key(halves, share_key, raw(i["iv"]))
        assert_equal r["opened"], b64u(C.open_share_key(halves, r["share_lock"]))
      else
        halves = i.key?("secret") ? C.portal_halves(raw(i["secret"]), i["n"]) : C::Halves.new(i["page_half"], i["api_half"])
        assert_equal expected(c), outcome { b64u(C.open_share_key(halves, i["share_lock"])) }
      end
    when "parallax_link"
      key = C.from_hex(i["key"])
      wrap, auth = C.parallax_link_keys(key, i["link_id"])
      assert_equal "parallax-session-sync/v1:link-salt:#{i["link_id"]}", st["salt"]
      assert_equal st["wrap"], b64u(wrap)
      assert_equal st["auth"], b64u(auth)
      assert_equal r["verifier"], C.parallax_verifier(key, i["link_id"])
    when "session_link"
      if index.zero?
        key = C.from_hex(i["key"])
        link = C.new_session_link(raw(i["share_key"]), i["link_id"], key, raw(i["iv"]))
        assert_equal r, { "id" => link.id, "key" => link.key, "verifier" => link.verifier, "wrapped" => link.wrapped }
        wrap, auth = C.parallax_link_keys(key, i["link_id"])
        assert_equal st["link_wrap"], b64u(wrap)
        assert_equal st["link_auth"], b64u(auth)
        assert_equal st["associated_data"], C.session_wrap_ad(i["link_id"])
        assert_equal i["share_key"], b64u(C.open_session_link(link.id, link.key, link.wrapped))
      else
        assert_equal expected(c), outcome { b64u(C.open_session_link(i["link_id"], i["key"], i["wrapped"])) }
      end
    when "session_code"
      code_key = raw(i["code_key"])
      if index.zero?
        assert_equal st["body_text"], C.start_body_text(i["link"], i["mode"])
        assert_equal st["body_hash"], C.start_body_hash(i["link"], i["mode"])
        assert_equal st["message"], C.session_code_message(i["account"], i["link"], i["mode"], i["at"], i["nonce"])
        code = C.session_code(code_key, i["account"], i["link"], i["mode"], i["at"], i["nonce"])
        assert_equal r, code
        assert C.check_session_code?(code_key, i["account"], i["link"], i["mode"], code)
      else
        passes = C.check_session_code?(code_key, i["account"], i["link"], i["mode"], { "at" => i["at"], "nonce" => i["nonce"], "mac" => i["mac"] })
        assert_equal({ "error" => c["error"] }, passes ? { "result" => true } : { "error" => "mismatch" })
      end
    when "start_token"
      if !i.key?("current_version") && !c.key?("error")
        token = C.start_token(raw(i["secret"]), i["app_id"])
        assert_equal r["start_token"], token
        assert_equal r["fingerprint"], C.fingerprint(token)
      else
        token = i["start_token"] || C.start_token(raw(i["secret"]), i["app_id"])
        got = outcome do
          C.check_start_token(i.fetch("current_version", 2), i["current_fingerprint"], i.fetch("secret_version", 2), token)
          { "accepted" => true }
        end
        assert_equal expected(c), got
      end
    when "confirm"
      value = i["app_value"] || i["receipt"]
      print = i["app_value_fingerprint"] || i["receipt_fingerprint"]
      if print
        got = C.matches_fingerprint?(value, print) ? { "result" => { "confirmed" => true } } : { "error" => "mismatch" }
        assert_equal expected(c), got
      elsif c.key?("error")
        assert_equal expected(c), outcome { C.fingerprint(value) }
      else
        assert_equal({ "result" => r["app_value_fingerprint"] || r["receipt_fingerprint"] }, outcome { C.fingerprint(value) })
      end
    when "webhook"
      timestamp = i["timestamp"].to_s
      if i.key?("secret")
        assert_equal st["signed"], "#{i["id"]}.#{timestamp}.#{i["body"]}"
        assert_equal r["signature"], C.sign_webhook(i["secret"], i["id"], timestamp, i["body"])
      else
        got = outcome do
          C.verify_webhook(i["secrets"], i["id"], timestamp, i["signature"], i["body"], i["now"])
          { "verified" => true }
        end
        assert_equal expected(c), got
      end
    when "encoding"
      assert_equal expected(c), outcome { C.to_hex(C.from_base64url(i["text"])) }
    else
      flunk "the SDK has no check for the group #{group}"
    end
  end

  CASES.each do |group, cases|
    cases.each_with_index do |c, index|
      define_method("test_#{group}: #{c["name"]}") { check(group, c, index) }
    end
  end
end

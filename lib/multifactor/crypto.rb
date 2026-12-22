# frozen_string_literal: true

require "openssl"
require "securerandom"

module Multifactor
  # The developer platform's cryptography, by hand: the
  # same steps as the shared module, which its shared cases pin and every SDK
  # runs unchanged. Symmetric only, from the standard library's
  # openssl: AES-256-GCM, HKDF, HMAC-SHA-384 and SHA-384, with SHA-256 where
  # an older format fixes it (Parallax's link format, Standard Webhooks). No
  # public-key code.
  module Crypto
    PLATFORM_V1 = "multifactor.platform.v1"
    SESSION_CODE_V1 = "multifactor.session.v1"
    METHOD_AES256GCM = "mf.v1.aes256gcm"
    SECRET_BYTES = 32
    CODE_KEY_BYTES = 48
    IV_BYTES = 12
    TAG_BYTES = 16
    WEBHOOK_TOLERANCE_SECONDS = 5 * 60
    PARALLAX_DOMAIN = "parallax-session-sync/v1"
    BASE32_LOWER = "abcdefghijklmnopqrstuvwxyz234567"

    # Why a step refused: malformed, unknown_method, wrong_key,
    # key_sent_whole, mismatch, secret_replaced or too_old.
    class CryptoError < StandardError
      attr_reader :code

      def initialize(code, message)
        @code = code
        super(message)
      end
    end

    Halves = Struct.new(:page_half, :api_half)
    SessionLink = Struct.new(:id, :key, :verifier, :wrapped) do
      def inspect = "#<SessionLink #{id}>"
    end

    module_function

    def label(name) = "#{PLATFORM_V1} #{name}"

    def refuse(code, message)
      raise CryptoError.new(code, message)
    end

    # ---------------------------------------------------------------- encoding

    def to_base64url(data) = [data].pack("m0").tr("+/", "-_").delete("=")

    # Strict: padding, `+`, `/`, white space, a length no encoding gives, or
    # a last character with unused bits set are refused.
    def from_base64url(text)
      refuse("malformed", "Not base64url.") unless text.is_a?(String) && text.match?(/\A[A-Za-z0-9_-]*\z/) && text.length % 4 != 1
      data = (text.tr("-_", "+/") + ("=" * ((4 - (text.length % 4)) % 4))).unpack1("m0")
      refuse("malformed", "Not base64url.") unless to_base64url(data) == text
      data
    rescue ArgumentError
      refuse("malformed", "Not base64url.")
    end

    def to_base64(data) = [data].pack("m0")

    def from_base64(text)
      text.unpack1("m0")
    rescue ArgumentError
      refuse("malformed", "Not base64.")
    end

    def to_hex(data) = data.unpack1("H*")

    # Lower-case hex only, as Parallax writes its keys.
    def from_hex(text)
      refuse("malformed", "Not lower-case hex.") unless text.match?(/\A(?:[0-9a-f]{2})*\z/)
      [text].pack("H*")
    end

    def decode_secret(text, length = SECRET_BYTES)
      data = from_base64url(text)
      refuse("malformed", "Expected #{length} bytes, got #{data.bytesize}.") unless data.bytesize == length
      data
    end

    # Equal in time that depends only on the lengths.
    def constant_time_equal?(left, right)
      left.bytesize == right.bytesize && OpenSSL.fixed_length_secure_compare(left, right)
    end

    def random_base32(length) = SecureRandom.random_bytes(length).bytes.map { |byte| BASE32_LOWER[byte % 32] }.join

    # ---------------------------------------------------------------- primitives

    def hkdf(hash, ikm, salt, info, length)
      # An empty salt is HashLen zero bytes, as RFC 5869 says.
      OpenSSL::KDF.hkdf(ikm, salt: salt, info: info, length: length, hash: hash)
    end

    def hkdf_sha384(ikm, salt, info, length = SECRET_BYTES) = hkdf("SHA384", ikm, salt, info, length)

    def sha384(data) = OpenSSL::Digest.digest("SHA384", data)

    def hmac_sha384(key, message) = OpenSSL::HMAC.digest("SHA384", key, message)

    # base64url of the SHA-384 of a 32-byte value's bytes.
    def fingerprint(value) = to_base64url(sha384(decode_secret(value)))

    def matches_fingerprint?(value, expected)
      constant_time_equal?(fingerprint(value), expected.to_s)
    rescue CryptoError
      false
    end

    # ---------------------------------------------------------------- envelopes

    def lock(key, plaintext, ad = "".b, iv = nil)
      iv ||= SecureRandom.random_bytes(IV_BYTES)
      refuse("malformed", "A 32-byte key, a 12-byte IV.") unless key.bytesize == SECRET_BYTES && iv.bytesize == IV_BYTES
      cipher = OpenSSL::Cipher.new("aes-256-gcm").encrypt
      cipher.key = key
      cipher.iv = iv
      cipher.auth_data = ad
      ct = cipher.update(plaintext) + cipher.final
      { "m" => METHOD_AES256GCM, "iv" => to_base64url(iv), "ct" => to_base64url(ct + cipher.auth_tag) }
    end

    # Opens a locked value, refusing an unknown method before anything else.
    def unlock(key, envelope, ad = "".b)
      refuse("malformed", "Not a locked value.") unless envelope.is_a?(Hash) && %w[m iv ct].all? { |part| envelope[part].is_a?(String) }
      refuse("unknown_method", "Unknown method #{envelope["m"].inspect}.") unless envelope["m"] == METHOD_AES256GCM
      iv = from_base64url(envelope["iv"])
      ct = from_base64url(envelope["ct"])
      refuse("malformed", "Not a locked value.") unless key.bytesize == SECRET_BYTES && iv.bytesize == IV_BYTES && ct.bytesize >= TAG_BYTES
      cipher = OpenSSL::Cipher.new("aes-256-gcm").decrypt
      cipher.key = key
      cipher.iv = iv
      cipher.auth_tag = ct[-TAG_BYTES..]
      cipher.auth_data = ad
      cipher.update(ct[0...-TAG_BYTES]) + cipher.final
    rescue OpenSSL::Cipher::CipherError
      refuse("wrong_key", "The locked value did not open.")
    end

    # ---------------------------------------------------------------- the API key

    def format_api_key(key_id, sent, kept)
      half = /\A[A-Za-z0-9_-]{43}\z/
      refuse("malformed", "Not an API key's parts.") unless key_id.match?(/\A[a-z2-7]{12}\z/) && sent.match?(half) && kept.match?(half)
      decode_secret(sent)
      decode_secret(kept)
      "mf_#{key_id}.#{sent}.#{kept}"
    end

    # Reads an Authorization header as our API does: nil when it does not
    # parse; `{ kind: :whole, key_id: }`; or `{ kind: :sent, key_id:, sent: }`.
    def read_credential(header)
      return nil unless header.is_a?(String) && header.start_with?("Bearer mf_")

      rest = header.delete_prefix("Bearer mf_")
      return nil if rest.match?(/\s/)

      parts = rest.split(".", -1)
      return nil unless parts[0].to_s.match?(/\A[a-z2-7]{12}\z/)
      return { kind: :whole, key_id: parts[0] } if parts.length >= 3
      return nil unless parts.length == 2 && parts[1].match?(/\A[A-Za-z0-9_-]{43}\z/)

      decode_secret(parts[1])
      { kind: :sent, key_id: parts[0], sent: parts[1] }
    rescue CryptoError
      nil
    end

    # ---------------------------------------------------------------- the app's secret

    def app_secret_lock_key(kept, key_id) = hkdf_sha384(decode_secret(kept), key_id.b, label("app-secret"))

    def app_secret_ad(app_id, key_id) = "#{app_id}\n#{key_id}".b

    def lock_app_secret(app_id, key_id, kept, secret, iv = nil)
      refuse("malformed", "An app's secret is 32 bytes.") unless secret.bytesize == SECRET_BYTES
      lock(app_secret_lock_key(kept, key_id), secret, app_secret_ad(app_id, key_id), iv)
    end

    def open_app_secret(app_id, key_id, kept, locked)
      secret = unlock(app_secret_lock_key(kept, key_id), locked, app_secret_ad(app_id, key_id))
      refuse("malformed", "An app's secret is 32 bytes.") unless secret.bytesize == SECRET_BYTES
      secret
    end

    # ---------------------------------------------------------------- a portal's halves

    def new_portal_salt = to_base64url(SecureRandom.random_bytes(SECRET_BYTES))

    def portal_halves(secret, n)
      refuse("malformed", "An app's secret is 32 bytes.") unless secret.bytesize == SECRET_BYTES
      salt = decode_secret(n)
      Halves.new(to_base64url(hkdf_sha384(secret, salt, label("page-half"))), to_base64url(hkdf_sha384(secret, salt, label("api-half"))))
    end

    def joined(halves) = decode_secret(halves.page_half) + decode_secret(halves.api_half)

    def share_lock_key(halves) = hkdf_sha384(joined(halves), "".b, label("share-lock"))

    def lock_share_key(halves, share_key, iv = nil)
      refuse("malformed", "A share's key is 32 bytes.") unless share_key.bytesize == SECRET_BYTES
      lock(share_lock_key(halves), share_key, "".b, iv)
    end

    def open_share_key(halves, locked)
      share_key = unlock(share_lock_key(halves), locked)
      refuse("malformed", "A share's key is 32 bytes.") unless share_key.bytesize == SECRET_BYTES
      share_key
    end

    # ---------------------------------------------------------------- Parallax's link format

    # Parallax's deriveLinkKeys: HKDF-SHA-256 into a wrap key and an auth key.
    def parallax_link_keys(key, link_id)
      refuse("malformed", "A link's key is 32 bytes.") unless key.bytesize == SECRET_BYTES
      salt = "#{PARALLAX_DOMAIN}:link-salt:#{link_id}".b
      [hkdf("SHA256", key, salt, "#{PARALLAX_DOMAIN}:link-wrap", SECRET_BYTES), hkdf("SHA256", key, salt, "#{PARALLAX_DOMAIN}:link-auth", SECRET_BYTES)]
    end

    def parallax_verifier(key, link_id) = to_hex(OpenSSL::Digest.digest("SHA256", parallax_link_keys(key, link_id)[1]))

    def grant_wrap_key(grant_key_hex, grant_link_id)
      key = from_hex(grant_key_hex)
      refuse("malformed", "A link's key is 64 hex.") unless key.bytesize == SECRET_BYTES
      parallax_link_keys(key, grant_link_id)[0]
    end

    def session_wrap_ad(link_id) = "#{PARALLAX_DOMAIN}:wrapped-grant:#{link_id}".b

    def new_session_link(share_key, link_id = nil, key = nil, iv = nil)
      refuse("malformed", "A share's key is 32 bytes.") unless share_key.bytesize == SECRET_BYTES
      link_id ||= random_base32(16)
      refuse("malformed", "Not a link id.") unless link_id.match?(/\A[a-z2-7]{16}\z/)
      key ||= SecureRandom.random_bytes(SECRET_BYTES)
      wrapped = lock(parallax_link_keys(key, link_id)[0], share_key, session_wrap_ad(link_id), iv)
      SessionLink.new(link_id, to_hex(key), parallax_verifier(key, link_id), wrapped)
    end

    def open_session_link(link_id, key_hex, wrapped) = unlock(parallax_link_keys(from_hex(key_hex), link_id)[0], wrapped, session_wrap_ad(link_id))

    # ---------------------------------------------------------------- the keyed code

    def session_code_key(halves) = hkdf_sha384(joined(halves), "".b, label("session-code"), CODE_KEY_BYTES)

    def start_body_text(link, mode)
      wrapped = link["wrapped"]
      [link["id"], link["verifier"], wrapped["m"], wrapped["iv"], wrapped["ct"], mode].join("\n")
    end

    def start_body_hash(link, mode) = to_base64url(sha384(start_body_text(link, mode)))

    def session_code_message(account, link, mode, at, nonce)
      refuse("malformed", "A time in whole seconds.") unless at.is_a?(Integer) && at >= 0
      [SESSION_CODE_V1, account, link["id"], start_body_hash(link, mode), at.to_s, nonce].join("\n")
    end

    def session_code(code_key, account, link, mode, at = nil, nonce = nil)
      at ||= Time.now.to_i
      nonce ||= to_base64url(SecureRandom.random_bytes(16))
      message = session_code_message(account, link, mode, at, nonce)
      { "at" => at, "nonce" => nonce, "mac" => to_base64url(hmac_sha384(code_key, message)) }
    end

    def check_session_code?(code_key, account, link, mode, code)
      expected = session_code(code_key, account, link, mode, code["at"], code["nonce"])
      constant_time_equal?(expected["mac"], code["mac"].to_s)
    rescue CryptoError
      false
    end

    # ---------------------------------------------------------------- the start token

    def start_token(secret, app_id)
      refuse("malformed", "An app's secret is 32 bytes.") unless secret.bytesize == SECRET_BYTES
      to_base64url(hkdf_sha384(secret, app_id.b, label("start-token")))
    end

    def check_start_token(current_version, current_fingerprint, secret_version, token)
      refuse("secret_replaced", "This app's secret was replaced. Start sessions with the current secret.") unless secret_version == current_version
      refuse("mismatch", "The start token does not match.") unless matches_fingerprint?(token, current_fingerprint)
      nil
    end

    # ---------------------------------------------------------------- Standard Webhooks

    def webhook_key(secret)
      refuse("malformed", "A webhook secret starts whsec_.") unless secret.start_with?("whsec_")
      key = from_base64(secret.delete_prefix("whsec_"))
      refuse("malformed", "A webhook secret is 24 to 64 bytes.") unless key.bytesize.between?(24, 64)
      key
    end

    def sign_webhook(secret, id, timestamp, body)
      "v1,#{to_base64(OpenSSL::HMAC.digest("SHA256", webhook_key(secret), "#{id}.#{timestamp}.#{body}"))}"
    end

    def verify_webhook(secrets, id, timestamp, signature, body, now = Time.now.to_i)
      timestamp = timestamp.to_s
      refuse("too_old", "The webhook's timestamp is too old or too new.") unless timestamp.match?(/\A\d+\z/) && (now - timestamp.to_i).abs <= WEBHOOK_TOLERANCE_SECONDS
      offered = signature.split(" ").reject(&:empty?)
      Array(secrets).each do |secret|
        expected = sign_webhook(secret, id, timestamp, body)
        return nil if offered.any? { |candidate| constant_time_equal?(candidate, expected) }
      end
      refuse("mismatch", "No webhook signature matched.")
    end
  end
end

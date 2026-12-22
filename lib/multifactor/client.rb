# frozen_string_literal: true

module Multifactor
  # The app's secret: our API hands each key its locked copy
  # of every version, and the SDK opens one with the key's kept half, which
  # never leaves this process. It is kept in memory only.
  class AppSecrets
    def initialize(api, accounts)
      @api = api
      @accounts = accounts
      @locks = nil
      @opened = {}
      @mutex = Mutex.new
    end

    def forget
      @mutex.synchronize do
        @locks = nil
        @opened.clear
      end
    end

    def read(again: false)
      @locks = @accounts.secret_locks if @locks.nil? || again
      @locks
    end

    def current
      locks = read
      [locks["app"], locks["secret_version"], version(locks["secret_version"])]
    end

    def version(version)
      @mutex.synchronize do
        return @opened[version] if @opened.key?(version)

        kept = @api.key.kept
        raise ArgumentError, "This call needs the whole API key, with its kept half: the SDK uses that half to open the app's secret, and never sends it." if kept.nil?

        locks = read
        entry = locks["locks"].find { |lock| lock["version"] == version }
        if entry.nil?
          # A version made since the locks were read: read them once more.
          locks = read(again: true)
          entry = locks["locks"].find { |lock| lock["version"] == version }
        end
        raise Crypto::CryptoError.new("malformed", "This key holds no lock for version #{version} of the app's secret.") if entry.nil?

        @opened[version] = Crypto.open_app_secret(locks["app"], locks["key"], kept, entry["lock"])
      end
    end
  end

  # The portal calls; `create` makes a portal with its halves.
  class Portals < PortalsResource
    FILLED = %w[n api_half page_half secret_version].freeze

    def initialize(api, secrets)
      super(api)
      @secrets = secrets
    end

    # Make a portal: the SDK picks its n, derives its two halves from the
    # app's current secret, and sends our API its half (both, for a phone
    # portal). The answer carries "page_half" for the developer's page to
    # hand the window; a phone portal has none.
    def create(body, idempotency_key: nil)
      given = body.transform_keys(&:to_s).reject { |name, _| FILLED.include?(name) }
      phone = given["form"].to_s == "phone"
      2.times do |attempt|
        _, version, secret = @secrets.current
        n = Crypto.new_portal_salt
        halves = Crypto.portal_halves(secret, n)
        sent = given.merge("n" => n, "api_half" => halves.api_half, "secret_version" => version)
        sent["page_half"] = halves.page_half if phone
        begin
          # A new body is a new call: it carries a retry key of its own.
          portal = super(sent, idempotency_key: attempt.zero? ? idempotency_key : nil)
          return portal.merge("page_half" => phone ? nil : halves.page_half)
        rescue Error => e
          raise unless attempt.zero? && e.code == "secret_replaced"

          @secrets.forget
        end
      end
    end
  end

  # The session calls; `start` starts a session by itself.
  class Sessions < SessionsResource
    FILLED = %w[link code secret_version start_token].freeze

    def initialize(api, secrets, accounts)
      super(api)
      @secrets = secrets
      @accounts = accounts
    end

    # Start a session on a connected account: one visit, by one browser.
    # The SDK opens the share with the halves of its own version of
    # the app's secret, makes the session's link and key itself (our API
    # never sees the key), proves the start with the share's
    # keyed code, and sends the start token of the app's current secret.
    def start(body, idempotency_key: nil)
      given = body.transform_keys(&:to_s).reject { |name, _| FILLED.include?(name) }
      raise ArgumentError, "A session needs an account: its acc_ id." if given["account"].to_s.empty?

      account = @accounts.get(given["account"])
      halves = Crypto.portal_halves(@secrets.version(account["secret_version"]), account["n"])
      share_key = Crypto.open_share_key(halves, account["share_key"])
      code_key = Crypto.session_code_key(halves)
      mode = given["mode"] || "browser"
      2.times do |attempt|
        link = Crypto.new_session_link(share_key)
        start_link = { "id" => link.id, "verifier" => link.verifier, "wrapped" => link.wrapped }
        code = Crypto.session_code(code_key, account["id"], start_link, mode)
        app_id, version, secret = @secrets.current
        sent = given.merge("mode" => mode, "link" => start_link, "code" => code, "secret_version" => version, "start_token" => Crypto.start_token(secret, app_id))
        begin
          return StartedSession.new(super(sent, idempotency_key: attempt.zero? ? idempotency_key : nil), link.key, self)
        rescue Error => e
          raise unless attempt.zero? && e.code == "secret_replaced"

          @secrets.forget
        end
      end
    end
  end

  # The SDK's one client. It has every call of the API (Base, made from the
  # document), and makes by itself what only the API key's kept half can: a
  # portal's two halves, and a session's link, keyed code, and start token.
  # An app never needs the command to do any of it.
  # `Multifactor::Client.new` reads MULTIFACTOR_API_KEY, and
  # calls https://api.multifactor.com/v1 or MULTIFACTOR_API_URL.
  class Client < Base
    attr_reader :portals, :sessions

    def initialize(api_key: nil, base_url: nil, max_retries: 2, timeout: 60)
      super(ApiClient.new(api_key: api_key, base_url: base_url, max_retries: max_retries, timeout: timeout))
      secrets = AppSecrets.new(api, accounts)
      @portals = Portals.new(api, secrets)
      @sessions = Sessions.new(api, secrets, accounts)
    end
  end
end

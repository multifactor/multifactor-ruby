# frozen_string_literal: true

# Generated from apps/api/public/openapi.json by sdks/generator. Do not edit.

module Multifactor
  # The values each of the document's enums takes.
  module Enums
    # Every error code, each with its own entry at https://multifactor.com/docs/api/errors#<code>.
    ERROR_CODE = ["invalid_request", "level_not_offered", "unauthorized", "key_sent_whole", "key_revoked", "secret_replaced", "app_suspended", "opener_not_allowed", "app_cannot_connect", "not_found", "account_limit", "bandwidth_limit", "account_needs_repair", "account_archived", "account_ended", "portal_ended", "idempotency_conflict", "webhook_endpoint_limit", "no_live_view", "replay_past_period", "rate_limited", "internal_error"].freeze
    # An access level: Read only, Read and write, Full access, or Custom (the actions in `custom`).
    ACCESS = ["read_only", "read_write", "full", "custom"].freeze
    # A kind of event an endpoint may choose.
    EVENT_TYPE = ["account.connected", "account.access_changed", "account.needs_repair", "account.repaired", "account.disconnected", "portal.completed", "portal.abandoned", "session.started", "session.ended", "app.suspended", "app.unsuspended"].freeze
    WEBHOOK_ACCOUNT_DISCONNECTED_REASON = ["disconnected_by_app", "stopped_by_person", "expired", "disconnected_by_multifactor", "app_deleted", "account_deleted", "unconfirmed"].freeze
    WEBHOOK_PORTAL_ABANDONED_REASON = ["declined", "cancelled", "expired", "account_limit", "unconfirmed"].freeze
    WEBHOOK_SESSION_ENDED_REASON = ["tab_closed", "idle", "ended_by_app", "time_ran_out", "unused", "ended_by_person", "share_stopped", "share_expired", "access_lowered", "needs_repair", "account_archived", "account_deleted", "app_deleted", "key_revoked", "app_suspended", "bandwidth_used_up"].freeze
    # `full`: every level it lists works. `partial`: it works with Full access only, or with limits.
    SERVICE_SUPPORT = ["full", "partial"].freeze
    # `connect` a new account (the default), `repair` an account whose sign-in stopped working, or `change` an account to more access or a later end.
    PORTAL_PURPOSE = ["connect", "repair", "change"].freeze
    # `popup` from a listed page (the default); `phone` for a phone app, opened in the phone's own browser sheet; `page` where no popup can open, as a whole page from a form a listed page posts.
    PORTAL_FORM = ["popup", "phone", "page"].freeze
    # Where the portal is.
    PORTAL_STATUS = ["open", "completed", "abandoned", "cancelled", "ended"].freeze
    # Why it did not complete; null otherwise.
    PORTAL_REASON = ["declined", "cancelled", "expired", "account_limit", "unconfirmed"].freeze
    # `connect` a new account (the default), `repair` an account whose sign-in stopped working, or `change` an account to more access or a later end.
    CREATE_PORTAL_PURPOSE = ["connect", "repair", "change"].freeze
    # `popup` from a listed page (the default); `phone` for a phone app, opened in the phone's own browser sheet; `page` where no popup can open, as a whole page from a form a listed page posts.
    CREATE_PORTAL_FORM = ["popup", "phone", "page"].freeze
    # `working`; `needs_repair`, when its sign-in stopped working; `archived`, while the person keeps it archived; `ended`, at its end date; `stopped`, when sharing was stopped.
    ACCOUNT_STATUS = ["working", "needs_repair", "archived", "ended", "stopped"].freeze
    # Why it ended or was stopped; null otherwise.
    ACCOUNT_REASON = ["disconnected_by_app", "stopped_by_person", "expired", "disconnected_by_multifactor", "app_deleted", "account_deleted", "unconfirmed"].freeze
    # `waiting` to be claimed, `live`, or `ended`.
    SESSION_STATUS = ["waiting", "live", "ended"].freeze
    # `browser` (the default): entered by a cookie or a typed key, with a live view and a replay. `header`: for a tool that keeps no cookies, entered by a request header, with no live view and no replay.
    SESSION_MODE = ["browser", "header"].freeze
    # Why it ended; null until it ends.
    SESSION_ENDED_REASON = ["tab_closed", "idle", "ended_by_app", "time_ran_out", "unused", "ended_by_person", "share_stopped", "share_expired", "access_lowered", "needs_repair", "account_archived", "account_deleted", "app_deleted", "key_revoked", "app_suspended", "bandwidth_used_up"].freeze
    # `browser` (the default): entered by a cookie or a typed key, with a live view and a replay. `header`: for a tool that keeps no cookies, entered by a request header, with no live view and no replay.
    START_SESSION_MODE = ["browser", "header"].freeze
    LOG_LINE_OUTCOME = ["allowed", "blocked", "ended"].freeze
    WEBHOOK_DELIVERY_STATUS = ["pending", "delivered", "failed"].freeze
    EVENT_EVENT = ["account.connected", "account.access_changed", "account.needs_repair", "account.repaired", "account.disconnected", "portal.completed", "portal.abandoned", "session.started", "session.ended", "app.suspended", "app.unsuspended", "test"].freeze
    # The organization's developer plan.
    USAGE_PLAN = ["free", "starter", "growth", "scale", "enterprise"].freeze
    # Which limit.
    LIMIT_ERROR_ERROR_LIMIT = ["api_calls_per_minute", "new_sessions_per_minute", "account_sessions_per_minute", "sessions_at_a_time", "connected_accounts", "bandwidth"].freeze
    USAGE_STOP_LIMIT = ["connected_accounts", "bandwidth"].freeze
    # `waiting` to be claimed, `live`, or `ended`.
    SESSIONS_STATUS = ["waiting", "live", "ended"].freeze
  end

  # The fields of each of the document's types, by name.
  FIELDS = {
    "WebhookAccountConnected" => ["id", "event", "at", "account"].freeze,
    "WebhookAccountAccessChanged" => ["id", "event", "at", "account"].freeze,
    "WebhookAccountNeedsRepair" => ["id", "event", "at", "account"].freeze,
    "WebhookAccountRepaired" => ["id", "event", "at", "account"].freeze,
    "WebhookAccountDisconnected" => ["id", "event", "at", "account", "reason"].freeze,
    "WebhookPortalCompleted" => ["id", "event", "at", "portal", "account"].freeze,
    "WebhookPortalAbandoned" => ["id", "event", "at", "portal", "reason"].freeze,
    "WebhookSessionStarted" => ["id", "event", "at", "session", "account"].freeze,
    "WebhookSessionEnded" => ["id", "event", "at", "session", "account", "reason"].freeze,
    "WebhookAppSuspended" => ["id", "event", "at", "app"].freeze,
    "WebhookAppUnsuspended" => ["id", "event", "at", "app"].freeze,
    "WebhookTest" => ["id", "event", "at", "app"].freeze,
    "Service" => ["id", "name", "domains", "logo_url", "support", "access", "sign_in_methods", "custom"].freeze,
    "ServiceList" => ["data", "next_cursor"].freeze,
    "ErrorObject" => ["error"].freeze,
    "LimitError" => ["error"].freeze,
    "Custom" => ["groups", "actions"].freeze,
    "Portal" => ["id", "purpose", "services", "access", "custom", "expires_at", "form", "url", "status", "reason", "account", "open_until", "created_at"].freeze,
    "CreatePortal" => ["purpose", "services", "access", "custom", "expires_at", "account", "form", "return_url", "n", "api_half", "page_half", "app_value_fingerprint", "secret_version"].freeze,
    "ConfirmPortal" => ["receipt", "app_value"].freeze,
    "Locked" => ["m", "iv", "ct"].freeze,
    "Account" => ["id", "service", "identifier", "access", "custom", "expires_at", "status", "reason", "portal", "connected_at", "n", "share_key", "secret_version"].freeze,
    "AccountList" => ["data", "next_cursor"].freeze,
    "UpdateAccount" => ["access", "custom", "expires_at"].freeze,
    "SecretLocks" => ["app", "key", "secret_version", "locks"].freeze,
    "Session" => ["id", "account", "status", "address", "mode", "created_at", "started_at", "ended_at", "ended_reason", "expires_at", "actions", "blocked", "claimed_by"].freeze,
    "KeyedCode" => ["at", "nonce", "mac"].freeze,
    "StartSession" => ["account", "access", "custom", "expires_in", "mode", "link", "code", "secret_version", "start_token"].freeze,
    "SessionList" => ["data", "next_cursor"].freeze,
    "LogLine" => ["line", "at", "text", "outcome", "reason", "level", "requests"].freeze,
    "LogLineList" => ["data", "next_cursor"].freeze,
    "ViewerToken" => ["token", "expires_at"].freeze,
    "ViewerEnded" => ["session", "views_ended_at"].freeze,
    "WebhookEndpoint" => ["id", "url", "events", "enabled", "failing_since", "created_at"].freeze,
    "WebhookEndpointList" => ["data", "next_cursor"].freeze,
    "WebhookEndpointWithSecret" => ["id", "url", "events", "enabled", "failing_since", "created_at", "secret"].freeze,
    "CreateWebhookEndpoint" => ["url", "events"].freeze,
    "UpdateWebhookEndpoint" => ["url", "events", "enabled"].freeze,
    "Deleted" => ["id", "deleted"].freeze,
    "WebhookEndpointSecret" => ["secret"].freeze,
    "WebhookDelivery" => ["id", "event", "endpoint", "url", "request_body", "status", "attempts", "response_status", "response_body", "last_attempt_at", "next_attempt_at", "delivered_at", "created_at"].freeze,
    "WebhookDeliveryList" => ["data", "next_cursor"].freeze,
    "Event" => ["id", "event", "at", "account", "portal", "session", "app", "reason"].freeze,
    "EventList" => ["data", "next_cursor"].freeze,
    "SendEvent" => ["endpoint"].freeze,
    "Usage" => ["plan", "accounts", "bandwidth", "sessions", "stop"].freeze,
    "UsageAccount" => ["used", "allowed", "app"].freeze,
    "UsageBandwidth" => ["used", "allowed", "app", "resets_at"].freeze,
    "UsageSession" => ["used", "allowed", "app"].freeze,
    "LogLineRequest" => ["method", "url", "status"].freeze,
    "StartSessionLink" => ["id", "verifier", "wrapped"].freeze,
    "SecretLocksLock" => ["version", "lock"].freeze,
    "AccountService" => ["id", "domain"].freeze,
    "LimitErrorError" => ["code", "message", "docs_url", "limit", "used", "allowed", "resets_at"].freeze,
    "ErrorError" => ["code", "message", "docs_url", "request_id"].freeze,
    "ServiceCustom" => ["groups", "actions"].freeze,
    "ServiceCustomGroup" => ["id", "name", "actions"].freeze,
    "ServiceCustomAction" => ["id", "name"].freeze,
    "CreatePortalCustom" => ["groups", "actions"].freeze,
    "UpdateAccountCustom" => ["groups", "actions"].freeze,
    "SessionClaimedBy" => ["ip", "browser"].freeze,
    "StartSessionCustom" => ["groups", "actions"].freeze,
    "UsageStop" => ["limit", "since", "resets_at"].freeze,
  }.freeze
end

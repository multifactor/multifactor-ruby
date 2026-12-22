# frozen_string_literal: true

# Generated from apps/api/public/openapi.json by sdks/generator. Do not edit.

module Multifactor
  # The calls of `services`.
  class ServicesResource

    def initialize(client)
      @client = client
    end

    # List services
    #
    # The sites Multifactor lists, a page at a time, with the access levels each has. Search with `q`, by name or domain.
    # Returns Page of Hash (Service).
    def list(q: nil, limit: nil, cursor: nil)
      @client.list("GET", "/v1/services", query: { "q" => q, "limit" => limit, "cursor" => cursor })
    end

    # Get a service
    #
    # One service, with its access levels, sign-in methods, and, where it has Custom, its groups and actions.
    # Returns Hash (Service).
    def get(service_id)
      @client.request("GET", "/v1/services/#{ApiClient.segment(service_id)}")
    end
  end

  # The calls of `portals`.
  class PortalsResource

    def initialize(client)
      @client = client
    end

    # Create a portal
    #
    # Ask one person to share an account with the app (`connect`), to repair one (`repair`), or to give one more access (`change`). It names no person: the window asks who they are. The SDK derives the portal's two halves from the app's secret and sends `n`, the API's half, and `secret_version`. A level a service does not have is refused, never turned into Full access. At the plan's number of connected accounts, a `connect` portal is refused before the window opens.
    # Returns Hash (Portal).
    def create(body, idempotency_key: nil)
      @client.request("POST", "/v1/portals", body: body, idempotent: true, idempotency_key: idempotency_key)
    end

    # Get a portal
    #
    # A portal and where it is: open, completed with its new account, abandoned, cancelled, or ended.
    # Returns Hash (Portal).
    def get(portal_id)
      @client.request("GET", "/v1/portals/#{ApiClient.segment(portal_id)}")
    end

    # Cancel a portal
    #
    # End an open portal. Nothing it would have shared is shared.
    # Returns Hash (Portal).
    def cancel(portal_id, idempotency_key: nil)
      @client.request("POST", "/v1/portals/#{ApiClient.segment(portal_id)}/cancel", idempotent: true, idempotency_key: idempotency_key)
    end

    # Confirm a portal
    #
    # For a `phone` or `page` portal: the share takes effect only when the app's server confirms it, with the receipt the window added to the return link and, for `phone`, the one-time value the phone app kept. Both go in the body, never in an address. A share not confirmed within 10 minutes is undone.
    # Returns Hash (Portal).
    def confirm(portal_id, body, idempotency_key: nil)
      @client.request("POST", "/v1/portals/#{ApiClient.segment(portal_id)}/confirm", body: body, idempotent: true, idempotency_key: idempotency_key)
    end
  end

  # The calls of `accounts`.
  class AccountsResource

    def initialize(client)
      @client = client
    end

    # List accounts
    #
    # The app's connected accounts whose share has not ended, newest first. Keep each account's id beside your own user: it is the only way to know whose an account is.
    # Returns Page of Hash (Account).
    def list(limit: nil, cursor: nil)
      @client.list("GET", "/v1/accounts", query: { "limit" => limit, "cursor" => cursor })
    end

    # Get an account
    #
    # One account: its service, its masked sign-in name, its access, its end, and whether it is working, needs repair, is archived, has ended, or was stopped.
    # Returns Hash (Account).
    def get(account_id)
      @client.request("GET", "/v1/accounts/#{ApiClient.segment(account_id)}")
    end

    # Update an account
    #
    # Lower the app's access, or bring the share's end forward. Every running session above the new level, or past the new end, ends at once. More access is a `change` portal.
    # Returns Hash (Account).
    def update(account_id, body)
      @client.request("PATCH", "/v1/accounts/#{ApiClient.segment(account_id)}", body: body)
    end

    # Disconnect an account
    #
    # Stop sharing: the app can no longer use the account, and its running sessions end.
    # Returns Hash (Account).
    def disconnect(account_id, idempotency_key: nil)
      @client.request("POST", "/v1/accounts/#{ApiClient.segment(account_id)}/disconnect", idempotent: true, idempotency_key: idempotency_key)
    end

    # Get the app's secret, locked to this key
    #
    # Every version of the app's secret, each locked to the calling key's kept half, and the current version. The SDK reads it to open accounts and to make portals and sessions; you never call it yourself.
    # Returns Hash (SecretLocks).
    def secret_locks
      @client.request("GET", "/v1/secret_locks")
    end
  end

  # The calls of `sessions.viewerTokens`.
  class SessionsViewerTokensResource

    def initialize(client)
      @client = client
    end

    # Create a viewer token
    #
    # A token for one view of this session: its live view while it runs, or its replay for 14 days after. Spent on its first use, within 5 minutes. Who may watch is your call.
    # Returns Hash (ViewerToken).
    def create(session_id, idempotency_key: nil)
      @client.request("POST", "/v1/sessions/#{ApiClient.segment(session_id)}/viewer_tokens", idempotent: true, idempotency_key: idempotency_key)
    end
  end

  # The calls of `sessions.viewers`.
  class SessionsViewersResource

    def initialize(client)
      @client = client
    end

    # End every view of a session
    #
    # Every open view of the session ends within 15 minutes.
    # Returns Hash (ViewerEnded).
    def end(session_id, idempotency_key: nil)
      @client.request("POST", "/v1/sessions/#{ApiClient.segment(session_id)}/viewers/end", idempotent: true, idempotency_key: idempotency_key)
    end
  end

  # The calls of `sessions`.
  class SessionsResource
    attr_reader :viewer_tokens
    attr_reader :viewers

    def initialize(client)
      @client = client
      @viewer_tokens = SessionsViewerTokensResource.new(client)
      @viewers = SessionsViewersResource.new(client)
    end

    # List sessions
    #
    # The app's sessions, newest first, kept for 30 days after they end. Narrow it to one account or one status.
    # Returns Page of Hash (Session).
    def list(account: nil, status: nil, limit: nil, cursor: nil)
      @client.list("GET", "/v1/sessions", query: { "account" => account, "status" => status, "limit" => limit, "cursor" => cursor })
    end

    # Start a session
    #
    # Start one visit by the app's agent to one account. The SDK makes the session's address and key itself, proves the start with the share's keyed code, and sends the current secret's start token; our API never sees the session's key. One hour unless asked, 24 hours at most, and never past the share's end. An account can have several sessions at a time, and each counts by itself toward the plan. One at a time is best: they share one sign-in, and some sites sign out an account that two browsers use at once.
    # Returns Hash (Session).
    def start(body, idempotency_key: nil)
      @client.request("POST", "/v1/sessions", body: body, idempotent: true, idempotency_key: idempotency_key)
    end

    # Get a session
    #
    # One session: its state, its times, its two counts, and why it ended.
    # Returns Hash (Session).
    def get(session_id)
      @client.request("GET", "/v1/sessions/#{ApiClient.segment(session_id)}")
    end

    # End a session
    #
    # End a session at once. Only this session ends: the account's others go on. Never refused by a limit, so an app at its cap can always free a place.
    # Returns Hash (Session).
    def end(session_id, idempotency_key: nil)
      @client.request("POST", "/v1/sessions/#{ApiClient.segment(session_id)}/end", idempotent: true, idempotency_key: idempotency_key)
    end

    # Read a session's log
    #
    # One line for each thing the agent did, allowed or blocked and why, with the requests behind it. Read on from any line with `after`, while the session runs. Kept for 30 days.
    # Returns Page of Hash (LogLine).
    def log(session_id, after: nil, limit: nil, cursor: nil)
      @client.list("GET", "/v1/sessions/#{ApiClient.segment(session_id)}/log", query: { "after" => after, "limit" => limit, "cursor" => cursor })
    end
  end

  # The calls of `webhookEndpoints`.
  class WebhookEndpointsResource

    def initialize(client)
      @client = client
    end

    # List webhook endpoints
    #
    # The app's endpoints, up to five.
    # Returns Page of Hash (WebhookEndpoint).
    def list(limit: nil, cursor: nil)
      @client.list("GET", "/v1/webhook_endpoints", query: { "limit" => limit, "cursor" => cursor })
    end

    # Add a webhook endpoint
    #
    # Add an endpoint: an `https` address that is not a private network's, and its choice of events (all eleven by default). It answers the endpoint's new secret once.
    # Returns Hash (WebhookEndpointWithSecret).
    def create(body, idempotency_key: nil)
      @client.request("POST", "/v1/webhook_endpoints", body: body, idempotent: true, idempotency_key: idempotency_key)
    end

    # Get a webhook endpoint
    #
    # One endpoint, and whether it is failing.
    # Returns Hash (WebhookEndpoint).
    def get(endpoint_id)
      @client.request("GET", "/v1/webhook_endpoints/#{ApiClient.segment(endpoint_id)}")
    end

    # Update a webhook endpoint
    #
    # Change its address or its events, or turn a switched-off endpoint on again. A change takes effect at once.
    # Returns Hash (WebhookEndpoint).
    def update(endpoint_id, body)
      @client.request("PATCH", "/v1/webhook_endpoints/#{ApiClient.segment(endpoint_id)}", body: body)
    end

    # Remove a webhook endpoint
    #
    # Nothing more is sent to it.
    # Returns Hash (Deleted).
    def delete(endpoint_id)
      @client.request("DELETE", "/v1/webhook_endpoints/#{ApiClient.segment(endpoint_id)}")
    end

    # Roll a webhook endpoint's secret
    #
    # Make a new secret, answered once. The old one keeps working for 24 hours: until then each delivery carries two signatures, the new one first.
    # Returns Hash (WebhookEndpointWithSecret).
    def roll_secret(endpoint_id, idempotency_key: nil)
      @client.request("POST", "/v1/webhook_endpoints/#{ApiClient.segment(endpoint_id)}/roll_secret", idempotent: true, idempotency_key: idempotency_key)
    end

    # Get a webhook endpoint's secret
    #
    # The endpoint's current secret, to check each delivery's signature.
    # Returns Hash (WebhookEndpointSecret).
    def get_secret(endpoint_id)
      @client.request("GET", "/v1/webhook_endpoints/#{ApiClient.segment(endpoint_id)}/secret")
    end

    # Send a test event
    #
    # Send a `test` event to this endpoint only, whatever events it chose.
    # Returns Hash (WebhookDelivery).
    def test(endpoint_id, idempotency_key: nil)
      @client.request("POST", "/v1/webhook_endpoints/#{ApiClient.segment(endpoint_id)}/test", idempotent: true, idempotency_key: idempotency_key)
    end
  end

  # The calls of `webhookDeliveries`.
  class WebhookDeliveriesResource

    def initialize(client)
      @client = client
    end

    # List deliveries
    #
    # Where events went, what came back, and their tries, newest first.
    # Returns Page of Hash (WebhookDelivery).
    def list(endpoint: nil, event: nil, limit: nil, cursor: nil)
      @client.list("GET", "/v1/webhook_deliveries", query: { "endpoint" => endpoint, "event" => event, "limit" => limit, "cursor" => cursor })
    end

    # Get a delivery
    #
    # One delivery: where it went, what we sent, what came back, and its tries.
    # Returns Hash (WebhookDelivery).
    def get(delivery_id)
      @client.request("GET", "/v1/webhook_deliveries/#{ApiClient.segment(delivery_id)}")
    end
  end

  # The calls of `events`.
  class EventsResource

    def initialize(client)
      @client = client
    end

    # List events
    #
    # The app's events of the last 30 days, newest first.
    # Returns Page of Hash (Event).
    def list(type: nil, limit: nil, cursor: nil)
      @client.list("GET", "/v1/events", query: { "type" => type, "limit" => limit, "cursor" => cursor })
    end

    # Get an event
    #
    # One event of the last 30 days.
    # Returns Hash (Event).
    def get(event_id)
      @client.request("GET", "/v1/events/#{ApiClient.segment(event_id)}")
    end

    # Send an event again
    #
    # Send an event of the last 30 days to one endpoint again. It keeps its id.
    # Returns Hash (WebhookDelivery).
    def send(event_id, body, idempotency_key: nil)
      @client.request("POST", "/v1/events/#{ApiClient.segment(event_id)}/send", body: body, idempotent: true, idempotency_key: idempotency_key)
    end
  end

  # The calls of `usage`.
  class UsageResource

    def initialize(client)
      @client = client
    end

    # Get usage
    #
    # The organization's developer plan, and its three counts against it, counted across all of its apps: connected accounts, bandwidth this month, and sessions at a time, each with this app's part. And the stop in force, if any.
    # Returns Hash (Usage).
    def get
      @client.request("GET", "/v1/usage")
    end
  end
end

gem install multifactor

# Multifactor for Ruby

People share their online accounts with your app through Multifactor, and your AI agent uses them in short sessions, without ever seeing a password. This gem is the SDK for Ruby, `multifactor`.

It supports Ruby 3.3, 3.4, and 4.0: every version that Ruby's makers still support. It uses only the standard library: `net/http`, `json`, and `openssl`.

## Your key

The SDK reads your app's API key from `MULTIFACTOR_API_KEY`, or takes it as `Multifactor::Client.new(api_key: ...)`. It sends only the key's first half; the second half stays on your server.

## Ask someone to share an account

```ruby
require "multifactor"

multifactor = Multifactor::Client.new

# On your server: a portal for one person, and the half your page hands the window.
portal = multifactor.portals.create({ services: ["amazon.com"], access: "full" })
puts portal["id"], portal["page_half"]
```

## Start a session

```ruby
session = multifactor.sessions.start({ account: "acc_Q3mZ8vT1sB6n" })

# A browser tool sets the session's cookie on its host, then opens its address.
cookie = session.cookie # __Host-plx-session-sync-key, for session.host
# When the agent is done:
session.end
```

A tool that keeps no cookies sends `session.header` with every request; a tool that can only open an address and type opens `session.address` and types `session.key`. A session is one visit, by one browser: if the address refuses your browser, `session.end_if_claimed` ends it and raises `Multifactor::SessionClaimedError` with the IP address and the browser of whoever opened it first. It lasts an hour unless you ask for longer, and 24 hours at most.

## Every call

Every call of the API is a method, by resource: `services`, `portals`, `accounts`, `sessions`, `webhook_endpoints`, `webhook_deliveries`, `events`, and `usage`. Answers are hashes, keyed as the API names them. Long lists come a page at a time; `each` reads them all:

```ruby
multifactor.accounts.list.each do |account|
  puts account["id"], account["status"]
end
```

Every call that makes something carries a retry key; pass `idempotency_key:` to choose it. Every error the API answers is a `Multifactor::Error` with its `code`, its sentence, and its `docs_url`.

## Check a webhook

```ruby
event = Multifactor::Webhooks.verify(request.body.read, request.headers, "whsec_...")
```

It refuses a delivery whose signature does not match, or that is more than five minutes old.

## More

The docs: https://multifactor.com/docs. The API's address is `https://api.multifactor.com/v1`; set `MULTIFACTOR_API_URL` to call another.

MIT licence.

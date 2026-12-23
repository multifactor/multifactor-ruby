# frozen_string_literal: true

# Generated from apps/api/public/openapi.json by sdks/generator. Do not edit.

module Multifactor
  # The one version of all eight SDKs (sdks/VERSION).
  VERSION = "1.0.0"

  # Every call of the API, by resource. `Multifactor::Client` adds what the
  # SDK does by itself.
  class Base
    attr_reader :api, :services, :portals, :accounts, :sessions, :webhook_endpoints, :webhook_deliveries, :events, :usage

    def initialize(api)
      @api = api
      @services = ServicesResource.new(api)
      @portals = PortalsResource.new(api)
      @accounts = AccountsResource.new(api)
      @sessions = SessionsResource.new(api)
      @webhook_endpoints = WebhookEndpointsResource.new(api)
      @webhook_deliveries = WebhookDeliveriesResource.new(api)
      @events = EventsResource.new(api)
      @usage = UsageResource.new(api)
    end
  end
end

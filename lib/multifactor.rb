# frozen_string_literal: true

# Multifactor's SDK for Ruby: `gem install multifactor`.
#
# Every call of the API, by resource (generated from the API's document into
# multifactor/generated), and what the SDK does by itself with the API key's
# kept half: a portal's two halves, and starting a session. Standard library
# only: net/http, json, and openssl.

require_relative "multifactor/generated/base"
require_relative "multifactor/generated/types"
require_relative "multifactor/api_client"
require_relative "multifactor/crypto"
require_relative "multifactor/generated/resources"
require_relative "multifactor/generated/calls"
require_relative "multifactor/session"
require_relative "multifactor/client"

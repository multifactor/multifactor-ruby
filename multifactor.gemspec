# frozen_string_literal: true

require_relative "lib/multifactor/generated/base"

Gem::Specification.new do |spec|
  spec.name = "multifactor"
  spec.version = Multifactor::VERSION
  spec.summary = "Multifactor's SDK for Ruby. Install it with: gem install multifactor"
  spec.description = "Install it with: gem install multifactor. People share their online accounts with your app through Multifactor, and your AI agent uses them in short sessions, without ever seeing a password."
  spec.authors = ["Multifactor"]
  spec.homepage = "https://multifactor.com/docs"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.3"
  spec.metadata = {
    "source_code_uri" => "https://github.com/multifactor/multifactor-ruby",
    "documentation_uri" => "https://multifactor.com/docs",
    "rubygems_mfa_required" => "true"
  }
  spec.files = Dir["lib/**/*.rb"] + ["README.md"]
  spec.require_paths = ["lib"]
end

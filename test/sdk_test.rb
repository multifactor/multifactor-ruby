# frozen_string_literal: true

# The gem's own facts: no public-key code and
# no plain comparison of a secret, Standard Webhooks' published test vector,
# and the README's install line.

require "json"
require "minitest/autorun"
require_relative "../lib/multifactor"

class SdkTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  # Ruby's public-key classes in openssl, and the usual gems that do the same.
  PUBLIC_KEY = /OpenSSL::PKey|\bPKey::|OpenSSL::X509|require\s+["'](rbnacl|ed25519|x25519|jwt|jose)["']|RbNaCl|Ed25519::/
  # A secret-named value compared with == or != against anything but a literal.
  PLAIN = /\b(\w*(?:secret|mac|signature|token|key|half|fingerprint|verifier)\w*)(?:\[[^\]]*\])?\s*(?:==|!=)\s*+(?!["'\d]|nil\b)/

  def plain_comparisons(source)
    source.scan(PLAIN).flatten.reject { |name| name.match?(/(version|id|ids|length|bytes|name|kind|count|size)\z/) }
  end

  def test_the_check_finds_a_planted_use_and_comparison
    assert_match PUBLIC_KEY, "key = OpenSSL::PKey::EC.generate('prime256v1')"
    assert_match PUBLIC_KEY, "require 'rbnacl'"
    assert_equal 1, plain_comparisons("return true if expected_mac == mac").size
    assert_empty plain_comparisons("refuse unless secret_version == current_version")
    assert_empty plain_comparisons("return nil if key == nil")
  end

  def test_no_file_uses_a_public_key_function_or_compares_a_secret_plainly
    sources = Dir[File.join(ROOT, "lib", "**", "*.rb")]
    refute_empty sources
    sources.each do |path|
      source = File.read(path)
      refute_match PUBLIC_KEY, source, path
      assert_empty plain_comparisons(source), path
    end
  end

  def test_standard_webhooks_published_vector
    vectors = JSON.parse(File.read(File.join(ROOT, "..", "standard-webhooks-vectors.json")))["vectors"]
    vectors.each do |v|
      at = v["timestamp"].to_i
      headers = { "Webhook-Id" => v["id"], "Webhook-Timestamp" => v["timestamp"], "Webhook-Signature" => v["signature"] }
      assert_equal JSON.parse(v["body"]), Multifactor::Webhooks.verify(v["body"], headers, v["secret"], now: at + 10)
      Multifactor::Webhooks.verify(v["body"], headers, v["secret"], now: at + 300)
      {
        [v["body"], v["secret"], at + 301] => "too_old",
        [v["body"], v["secret"], at - 301] => "too_old",
        ["#{v["body"]} ", v["secret"], at] => "mismatch",
        [v["body"], "whsec_#{"A" * 32}", at] => "mismatch"
      }.each do |(body, secret, now), code|
        error = assert_raises(Multifactor::Webhooks::VerificationError) { Multifactor::Webhooks.verify(body, headers, secret, now: now) }
        assert_equal code, error.code
      end
    end
    error = assert_raises(Multifactor::Webhooks::VerificationError) { Multifactor::Webhooks.verify("{}", {}, "whsec_x") }
    assert_equal "malformed", error.code
  end

  def test_the_gem
    assert_equal "gem install multifactor", File.readlines(File.join(ROOT, "README.md"), chomp: true).first
    spec = Gem::Specification.load(File.join(ROOT, "multifactor.gemspec"))
    assert_equal "multifactor", spec.name
    assert_equal "MIT", spec.license
    assert_includes spec.summary, "gem install multifactor"
    assert_equal File.read(File.join(ROOT, "..", "VERSION")).strip, spec.version.to_s
    assert_equal Gem::Requirement.new(">= 3.3"), spec.required_ruby_version
  end
end

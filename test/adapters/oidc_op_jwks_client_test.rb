# typed: false
# frozen_string_literal: true

require "test_helper"

class OidcOpJwksClientTest < ActiveSupport::TestCase
  setup do
    @key = OpenSSL::PKey::RSA.generate(3072)
    @ps256 = JitSecurityJwtJwk.export_public(@key, kid: "ps256-key")
    @rs256 = @ps256.merge("alg" => "RS256", "kid" => "rs256-key")
    @uri = "https://keys.example.test/.well-known/jwks.json"
    @clock = -> { Time.utc(2026, 11, 27) }
  end

  test "mixed JWKS caches only the PS256 key and reports the RS256 kid as unknown" do
    fetches = 0
    client = OidcOpJwksClient.new(
      jwks_uri: @uri, clock: @clock, limiter: OidcJwksRefetchLimiter::LocalWindow.new(clock: @clock),
      fetcher: lambda {
        fetches += 1
        JSON.generate("keys" => [@rs256, @ps256])
      },
    )

    result = client.lookup("ps256-key")

    assert_predicate result, :found?
    assert_equal @key.public_key.to_der, result.key.to_der
    assert_predicate client.lookup("ps256-key"), :found?

    result = client.lookup("rs256-key")

    assert_predicate result, :invalid?
    assert_equal "unknown_kid", result.reason
    assert_nil result.key
    assert_equal 1, fetches
  end

  test "RS256-only JWKS is unavailable and the public JWK validator still rejects RS256" do
    client = OidcOpJwksClient.new(
      jwks_uri: @uri, clock: @clock, limiter: OidcJwksRefetchLimiter::LocalWindow.new(clock: @clock),
      fetcher: -> { JSON.generate("keys" => [@rs256]) },
    )

    result = client.lookup("rs256-key")

    assert_predicate result, :unavailable?
    assert_equal "fetch_failed", result.reason
    assert_raises(JitSecurityJwtJwk::Error) { JitSecurityJwtJwk.normalize_public(@rs256) }
  end

  test "invalid documents and invalid PS256 keys are refused even when a valid key is present" do
    weak_key = JWT::JWK.new(OpenSSL::PKey::RSA.generate(2048)).export.stringify_keys
    invalid_documents = {
      non_object: [],
      missing_keys: {},
      non_array_keys: { "keys" => {} },
      empty_keys: { "keys" => [] },
      non_object_entry: { "keys" => [@ps256, nil] },
      private_ps256: { "keys" => [@ps256.merge("d" => nil)] },
      private_rs256: { "keys" => [@ps256, @rs256.merge("d" => nil)] },
      missing_modulus: { "keys" => [@ps256, @ps256.except("n").merge("kid" => "missing-modulus")] },
      wrong_use: { "keys" => [@ps256, @ps256.merge("kid" => "wrong-use", "use" => "enc")] },
      wrong_type: { "keys" => [@ps256, @ps256.merge("kid" => "wrong-type", "kty" => "EC")] },
      short_modulus: { "keys" => [@ps256, @ps256.merge("kid" => "weak-key", "n" => weak_key.fetch("n"))] },
      malformed_kid: { "keys" => [@ps256, @ps256.merge("kid" => "")] },
      duplicate_kid: { "keys" => [@ps256, @ps256, @rs256] },
    }
    invalid_documents.each do |name, document|
      client = OidcOpJwksClient.new(
        jwks_uri: @uri, clock: @clock, limiter: OidcJwksRefetchLimiter::LocalWindow.new(clock: @clock),
        fetcher: -> { JSON.generate(document) },
      )

      result = client.lookup("ps256-key")

      assert_predicate result, :unavailable?, name.to_s
      assert_equal "fetch_failed", result.reason, name.to_s
    end
  end

  test "key count limit includes skipped entries below at and above the limit" do
    limit = OidcOpJwksClient::MAXIMUM_KEYS
    { limit - 1 => :found, limit => :found, limit + 1 => :unavailable }.each do |count, status|
      entries = [@ps256] + Array.new(count - 1) { |index| @rs256.merge("kid" => "rs256-#{index}") }
      client = OidcOpJwksClient.new(
        jwks_uri: @uri, clock: @clock, limiter: OidcJwksRefetchLimiter::LocalWindow.new(clock: @clock),
        fetcher: -> { JSON.generate("keys" => entries) },
      )

      assert_equal status, client.lookup("ps256-key").status, "key count #{count}"
    end
  end

  test "response byte limit applies below at and above the limit before filtering" do
    limit = OidcOpJwksClient::MAXIMUM_RESPONSE_BYTES
    json = JSON.generate("keys" => [@ps256, @rs256])
    { limit - 1 => :found, limit => :found, limit + 1 => :unavailable }.each do |size, status|
      client = OidcOpJwksClient.new(
        jwks_uri: @uri, clock: @clock, limiter: OidcJwksRefetchLimiter::LocalWindow.new(clock: @clock),
        fetcher: -> { json.ljust(size) },
      )

      assert_equal status, client.lookup("ps256-key").status, "response size #{size}"
    end
  end

  test "malformed key identifiers are refused before a fetch" do
    fetcher_called = false
    client = OidcOpJwksClient.new(
      jwks_uri: "https://keys.example.test/.well-known/jwks.json",
      fetcher: lambda {
        fetcher_called = true
        { "keys" => [] }
      },
      limiter: nil,
    )

    result = client.lookup("\u0001invalid")

    assert_predicate result, :invalid?
    assert_equal "malformed_kid", result.reason
    assert_not fetcher_called
  end
end

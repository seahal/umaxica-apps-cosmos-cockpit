# frozen_string_literal: true

require "test_helper"
require "jwt"

class ClientAuthApiRequestVerifierTest < ActiveSupport::TestCase
  Lookup =
    Data.define(:status, :key, :reason) do
      def unavailable? = status == :unavailable

      def found? = status == :found
    end

  class FakeJwksClient
    def initialize(key)
      @key = key
    end

    def lookup(kid)
      return Lookup.new(status: :invalid, key: nil, reason: "unknown_kid") unless kid == "auth-kid"

      Lookup.new(status: :found, key: @key, reason: nil)
    end
  end

  setup do
    @key = OpenSSL::PKey::RSA.generate(2048)
    @now = Time.current
  end

  test "verifies a bounded one-purpose PS256 credential lookup request" do
    token = issue_request(operation: "credential_lookup", attributes: { "credential_id" => "Y3JlZGVudGlhbA" })

    result = ClientAuthApiRequestVerifier.new(token:, jwks_client: FakeJwksClient.new(@key.public_key), now: @now).call

    assert_predicate result, :verified?
    assert_equal "credential_lookup", result.claims.fetch("operation")
    assert_equal "Y3JlZGVudGlhbA", result.claims.fetch("credential_id")
  end

  test "rejects an extra claim even when the request signature is valid" do
    token = issue_request(
      operation: "credential_lookup",
      attributes: { "credential_id" => "Y3JlZGVudGlhbA", "scope" => "admin" },
    )

    result = ClientAuthApiRequestVerifier.new(token:, jwks_client: FakeJwksClient.new(@key.public_key), now: @now).call

    assert_equal :invalid, result.status
    assert_equal "claim_set", result.reason
  end

  test "rejects another audience and an expired request" do
    wrong_audience = issue_request(
      operation: "credential_lookup", attributes: { "credential_id" => "Y3JlZGVudGlhbA" }, aud: "https://elsewhere.test",
    )
    expired = issue_request(
      operation: "credential_lookup", attributes: { "credential_id" => "Y3JlZGVudGlhbA" }, exp_delta: -1,
    )

    [wrong_audience, expired].each do |token|
      result = ClientAuthApiRequestVerifier.new(
        token:, jwks_client: FakeJwksClient.new(@key.public_key),
        now: @now,
      ).call

      assert_equal :invalid, result.status
    end
  end

  test "Org credential requests are isolated from App and cannot start registration" do
    issuer = Rails.configuration.x.boot_config.fetch(:hosts).auth_staff.to_s
    attributes = { "credential_id" => "Y3JlZGVudGlhbA" }
    lookup = issue_request(operation: "credential_lookup", attributes:, issuer:)
    registration = issue_request(operation: "registration_start", attributes: {}, issuer:)
    options = { jwks_client: FakeJwksClient.new(@key.public_key), now: @now }

    assert_predicate ClientAuthApiRequestVerifier.new(token: lookup, realm: :org, **options).call, :verified?
    assert_equal "issuer", ClientAuthApiRequestVerifier.new(token: lookup, **options).call.reason
    assert_equal "claim_set",
                 ClientAuthApiRequestVerifier.new(token: registration, realm: :org, **options).call.reason
  end

  test "Org credential commit accepts only the Operator subject format" do
    issuer = ClientRegistrationPeerValue.org_auth_origin
    attributes = {
      "credential_id" => "Y3JlZGVudGlhbA",
      "auth_time" => @now.to_i,
      "user_verified" => true,
      "user_present" => true,
      "sign_count" => 0,
    }
    options = { realm: :org, jwks_client: FakeJwksClient.new(@key.public_key), now: @now }
    valid = issue_request(operation: "credential_commit", attributes: attributes.merge("sub" => "2" * 16), issuer:)
    wrong = issue_request(operation: "credential_commit", attributes: attributes.merge("sub" => "a" * 21), issuer:)

    assert_predicate ClientAuthApiRequestVerifier.new(token: valid, **options).call, :verified?
    assert_equal "sub", ClientAuthApiRequestVerifier.new(token: wrong, **options).call.reason
  end

  test "social sign in requires a fresh App-only proof with a matching provider issuer" do
    operation = "social_authentication"
    attributes = {
      "mth" => "apple",
      "piss" => "https://appleid.apple.com",
      "idf" => "fixture.apple.subject",
      "paud" => "app.example.registration",
      "prf" => @now.to_i,
    }
    options = { jwks_client: FakeJwksClient.new(@key.public_key), now: @now }
    valid = issue_request(operation:, attributes:)
    mismatched = issue_request(operation:, attributes: attributes.merge("piss" => "https://accounts.google.com"))
    stale = issue_request(operation:, attributes: attributes.merge("prf" => @now.to_i - 121))
    org = issue_request(operation:, attributes:, issuer: ClientRegistrationPeerValue.org_auth_origin)

    assert_predicate ClientAuthApiRequestVerifier.new(token: valid, **options).call, :verified?
    assert_equal "social_proof", ClientAuthApiRequestVerifier.new(token: mismatched, **options).call.reason
    assert_equal "proof_time", ClientAuthApiRequestVerifier.new(token: stale, **options).call.reason
    assert_equal "claim_set", ClientAuthApiRequestVerifier.new(token: org, realm: :org, **options).call.reason
  end

  private

  def issue_request(operation:, attributes:, aud: ClientRegistrationPeerValue.base_origin,
                    issuer: ClientRegistrationPeerValue.auth_origin, exp_delta: 60)
    iat = @now.to_i
    JWT.encode(
      {
        "iss" => issuer,
        "aud" => aud,
        "iat" => iat,
        "exp" => iat + exp_delta,
        "jti" => SecureRandom.uuid,
        "request_id" => SecureRandom.uuid,
        "operation" => operation,
      }.merge(attributes),
      @key, JitSecurityJwtJwk::ALGORITHM,
      { "typ" => ClientAuthApiRequestVerifier::TOKEN_TYPE, "kid" => "auth-kid" },
    )
  end
end

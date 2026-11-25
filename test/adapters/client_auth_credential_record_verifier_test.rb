# frozen_string_literal: true

require "test_helper"
require "jwt"

class ClientAuthCredentialRecordVerifierTest < ActiveSupport::TestCase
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
    @now = Time.zone.parse("2026-11-18T12:00:00Z")
  end

  test "accepts an Access-signed immutable app passkey record" do
    token = issue_record

    result = ClientAuthCredentialRecordVerifier.new(
      token:, jwks_client: FakeJwksClient.new(@key.public_key), now: @now,
    ).call

    assert_predicate result, :verified?
    assert_equal "client_public_id_1234", result.claims.fetch("sub")
    assert_equal "app", result.claims.fetch("realm")
  end

  test "rejects a record from another realm or with extra claims" do
    other_realm = issue_record(realm: "org")
    extra = issue_record(extra: { "counter" => 10 })

    [other_realm, extra].each do |token|
      result = ClientAuthCredentialRecordVerifier.new(
        token:, jwks_client: FakeJwksClient.new(@key.public_key), now: @now,
      ).call

      assert_equal :invalid, result.status
    end
  end

  private

  def issue_record(realm: "app", extra: {})
    JWT.encode(
      {
        "iss" => ClientRegistrationPeerValue.auth_origin,
        "aud" => ClientRegistrationPeerValue.base_origin,
        "iat" => @now.to_i,
        "sub" => "client_public_id_1234",
        "realm" => realm,
        "credential_id" => "Y3JlZGVudGlhbA",
        "public_key" => "cHVibGljLWtleQ",
        "user_handle" => "dXNlci1oYW5kbGU",
        "backup_eligible" => true,
        "sign_count" => 0,
        "version" => 1,
      }.merge(extra),
      @key, JitSecurityJwtJwk::ALGORITHM,
      { "typ" => ClientAuthCredentialRecordVerifier::TOKEN_TYPE, "kid" => "auth-kid" },
    )
  end
end

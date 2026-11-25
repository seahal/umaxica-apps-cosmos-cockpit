# frozen_string_literal: true

require "test_helper"
require "jwt"

class Base::App::Api::V0::PasskeyIdentityLookupTest < ActionDispatch::IntegrationTest
  class FakeJwksClient
    def initialize(key)
      @key = key
    end

    def lookup(kid)
      return OidcOpJwksClient::Lookup.new(status: :invalid, key: nil, reason: "unknown_kid") unless
        kid == "test-auth-app"

      OidcOpJwksClient::Lookup.new(status: :found, key: @key, reason: nil)
    end
  end

  setup do
    @original_forgery_protection = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    @key = OpenSSL::PKey::RSA.generate(2048)
    @host = URI.parse(ClientRegistrationPeerValue.base_origin).host
    @path = "/api/v0/client-authentication-proof"
  end

  teardown do
    ActionController::Base.allow_forgery_protection = @original_forgery_protection
  end

  test "returns a signed App subject for an effective verified contact" do
    client = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    ClientEmailStatus.ensure_defaults!
    email = "fixture-#{SecureRandom.hex(8)}@example.test"
    ClientEmail.create!(
      user: client,
      address: email,
      user_email_status_id: ClientEmailStatus::VERIFIED,
      binding_finalized_at: Client.database_now,
    )
    now = Time.current.to_i
    request_id = SecureRandom.uuid
    token = JWT.encode(
      {
        "iss" => ClientRegistrationPeerValue.auth_origin,
        "aud" => ClientRegistrationPeerValue.base_origin,
        "iat" => now,
        "exp" => now + 60,
        "jti" => SecureRandom.uuid,
        "request_id" => request_id,
        "operation" => "passkey_identity_lookup",
        "identifier" => email,
      },
      @key,
      "PS256",
      { "typ" => ClientAuthApiRequestVerifier::TOKEN_TYPE, "kid" => "test-auth-app" },
    )
    jwks = FakeJwksClient.new(@key.public_key)

    OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { jwks }) do
      post @path,
           params: { request_jwt: token },
           as: :json,
           headers: {
             "Host" => @host,
             "Accept" => "application/json",
             "Content-Type" => "application/json",
             "Sec-Fetch-Site" => "same-site",
           }
    end

    assert_response :ok
    response_token = response.parsed_body.fetch("response_jwt")
    header = JitSecurityJwtRegistry.parse_header(response_token)
    public_key = JitSecurityJwtKeyring.public_key_for(header.fetch("kid"), issuer_id: "surface:BASE_APP")
    claims, = JWT.decode(
      response_token,
      public_key,
      true,
      algorithms: ["PS256"],
      verify_iss: true,
      iss: ClientRegistrationPeerValue.base_origin,
      verify_aud: true,
      aud: ClientRegistrationPeerValue.auth_origin,
      required_claims: %w(iss aud iat exp jti request_id operation result),
      leeway: 0,
    )

    assert_equal "passkey_identity_lookup", claims.fetch("operation")
    assert_equal "resolved", claims.fetch("result")
    assert_equal client.public_id, claims.fetch("sub")
  end
end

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

  %i(email telephone).product([true, false]).each do |kind, verified|
    test "NORMAL passkey identity lookup for #{kind} with VERIFIED=#{verified}" do
      client = Client.create!(
        security_mode_id: SecurityModeConfigurable::NORMAL,
        status_id: ClientStatus::ACTIVE,
        visibility_id: ClientVisibility::USER,
      )
      if kind == :email
        ClientEmailStatus.ensure_defaults!
        identifier = "fixture-#{SecureRandom.hex(8)}@example.test"
        status = verified ? ClientEmailStatus::VERIFIED : ClientEmailStatus::VERIFIED_WITH_SIGN_UP
        ClientEmail.create!(
          user: client, address: identifier, user_email_status_id: status,
          binding_finalized_at: Client.database_now,
        )
      else
        ClientTelephoneStatus.ensure_defaults!
        identifier = "+819012345683"
        status = verified ? ClientTelephoneStatus::VERIFIED : ClientTelephoneStatus::VERIFIED_WITH_SIGN_UP
        ClientTelephone.create!(
          user: client, number: identifier, user_identity_telephone_status_id: status,
          binding_finalized_at: Client.database_now,
        )
      end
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
          "identifier" => identifier,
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
      if verified
        assert_equal "resolved", claims.fetch("result")
        assert_equal client.public_id, claims.fetch("sub")
      else
        assert_equal "not_active", claims.fetch("result")
        assert_not claims.key?("sub")
      end
    end
  end
end

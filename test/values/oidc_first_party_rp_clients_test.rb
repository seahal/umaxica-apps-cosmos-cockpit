# typed: false
# frozen_string_literal: true

require "test_helper"

class OidcFirstPartyRpClientsTest < ActiveSupport::TestCase
  setup do
    OidcClientRegistry::CLIENTS_CACHE.set(nil)
  end

  test "registers first-party RPs with unique ids namespaces and callback paths" do
    OidcRpSurfaceMap.first_party_rp_client_ids.each do |client_id|
      client = OidcClientRegistry.find!(client_id)

      assert_equal client_id, client.client_id
      assert_equal client_id, client.aud
      assert_predicate client, :private_key_jwt_client?
      assert client.redirect_uris.any? { |uri| uri.end_with?("/oidc/callback") },
             "#{client_id} missing /oidc/callback"
      assert client.post_logout_redirect_uris.any? { |uri| URI.parse(uri).path == "/sign/out/completion" },
             "#{client_id} missing /sign/out/completion"
      assert_predicate(
        JitSecurityJwtRegistry.private_key_for("oidc_client:#{client.jwt_namespace}"),
        :present?,
        "#{client_id} missing private key for #{client.jwt_namespace}",
      )
    end

    namespaces =
      OidcRpSurfaceMap.first_party_rp_client_ids.map do |client_id|
        OidcClientRegistry.find!(client_id).jwt_namespace
      end

    assert_equal 3, namespaces.uniq.size
    assert_equal(
      %w(BASE_RP_APP_WW BASE_RP_ORG_WW TECH_ORG_WW),
      namespaces,
    )
    assert_equal 3, OidcRpSurfaceMap.first_party_rp_client_ids.size
    assert_predicate OidcRpSurfaceMap, :unique_client_ids?
  end

  test "every first-party assertion signs only the C1 claims with the shared PS256 repository keyset" do
    OidcRpSurfaceMap.first_party_rp_client_ids.each do |client_id|
      client = OidcClientRegistry.find!(client_id)
      hosts = Rails.configuration.x.boot_config.fetch(:hosts)
      issuer_host =
        case client.resource_type
        when "client" then hosts.visa_service.host
        when "operator" then hosts.visa_staff.host
        else raise ArgumentError, "unsupported OIDC resource type: #{client.resource_type.inspect}"
        end
      issuer_origin = Oidc::AcmeServiceOrigin.from_configured_host(issuer_host, default_scheme: "https")
      issued_at = Time.utc(2026, 11, 20, 0, 0)
      jti = "first-party-test-#{client_id}"
      assertion = OidcClientAssertionJwt.issue(client_id:, issuer_origin:, now: issued_at, jti:)
      claims, header = JWT.decode(assertion, nil, false)
      issuer_id = "oidc_client:#{client.jwt_namespace}"
      signing_kid = JitSecurityJwtKeyring.active_kid(issuer_id)
      expected_kid = (client_id == "base-org-ww") ? "#{signing_kid}-base-org-ww" : signing_kid
      public_key = JitSecurityJwtRegistry.public_key_for(issuer_id, signing_kid)
      verified_claims, = JWT.decode(assertion, public_key, true, algorithms: ["PS256"], verify_expiration: false)

      assert_equal "PS256", header.fetch("alg"), client_id
      assert_equal OidcClientAssertionJwt::TOKEN_TYPE, header.fetch("typ"), client_id
      assert_equal expected_kid, header.fetch("kid"), client_id
      assert_equal(
        {
          "iss" => client_id,
          "sub" => client_id,
          "aud" => issuer_origin.origin,
          "jti" => jti,
          "iat" => issued_at.to_i,
          "exp" => (issued_at + 60.seconds).to_i,
        },
        claims,
        client_id,
      )
      assert_equal claims, verified_claims, client_id
      assert_equal JitSecurityJwtRegistry.issuer("auth").jwks,
                   JitSecurityJwtRegistry.issuer(issuer_id).jwks,
                   client_id
    end
  end
end

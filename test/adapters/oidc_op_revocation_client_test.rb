# frozen_string_literal: true

require "test_helper"

class OidcOpRevocationClientTest < ActiveSupport::TestCase
  UnsupportedClient = Data.define(:client_id, :resource_type, :registered_token_endpoint_auth_method)
  APP_CLIENT_ID = RpCellBinding.fetch("rp_base_app").client_id

  { app: :visa_service, org: :visa_staff }.each do |realm, visa_host|
    test "Base #{realm} refresh revocation uses the exact Visa endpoint and private_key_jwt form body" do
      registered_client_id = RpCellBinding.fetch("rp_base_#{realm}").client_id
      visa_origin = Oidc::AcmeServiceOrigin.from_configured_host(
        Rails.configuration.x.boot_config.fetch(:hosts).public_send(visa_host).host, default_scheme: "https",
      )
      endpoint = "#{visa_origin.origin}/discovered-revoke"
      captured_body = nil
      stubs =
        Faraday::Adapter::Test::Stubs.new do |stub|
          stub.post(endpoint) do |request|
            captured_body = URI.decode_www_form(request.body).to_h
            [200, { "Content-Type" => "application/json" }, "{}"]
          end
        end

      OidcClientAssertionJwt.stub(
        :issue, ->(client_id:, issuer_origin:) {
          assert_equal registered_client_id, client_id
          assert_equal visa_origin, issuer_origin
          "test-client-assertion"
        },
      ) do
        OidcOpDiscoveryClient.stub(:endpoint, endpoint) do
          stub_outbound_http(stubs) do
            result = OidcOpRevocationClient.revoke(
              token: "bound-refresh-token", client_id: registered_client_id, origin: visa_origin,
            )

            assert_predicate result, :success?
          end
        end
      end
      stubs.verify_stubbed_calls

      assert_equal(
        %w(client_assertion client_assertion_type client_id token token_type_hint),
        captured_body.keys.sort,
      )
      assert_equal registered_client_id, captured_body.fetch("client_id")
      assert_equal OidcClientAssertionJwt::ASSERTION_TYPE, captured_body.fetch("client_assertion_type")
      assert_equal "test-client-assertion", captured_body.fetch("client_assertion")
      assert_equal "bound-refresh-token", captured_body.fetch("token")
      assert_equal "refresh_token", captured_body.fetch("token_type_hint")
      assert_nil captured_body["client_secret"]
    end
  end

  test "an HTTP rejection does not retry the Refresh Token request" do
    visa_origin = Oidc::AcmeServiceOrigin.from_configured_host(
      Rails.configuration.x.boot_config.fetch(:hosts).visa_service.host, default_scheme: "https",
    )
    endpoint = "#{visa_origin.origin}/discovered-revoke"
    calls = 0
    stubs =
      Faraday::Adapter::Test::Stubs.new do |stub|
        stub.post(endpoint) do |_request|
          calls += 1
          [400, { "Content-Type" => "application/json" }, "{}"]
        end
      end

    OidcClientAssertionJwt.stub(:issue, ->(**) { "test-client-assertion" }) do
      OidcOpDiscoveryClient.stub(:endpoint, endpoint) do
        stub_outbound_http(stubs) do
          result = OidcOpRevocationClient.revoke(
            token: "bound-refresh-token", client_id: APP_CLIENT_ID, origin: visa_origin,
          )

          assert_equal :rejected, result.outcome
        end
      end
    end
    stubs.verify_stubbed_calls

    assert_equal 1, calls
  end

  test "a transient network failure retries once with a fresh client assertion" do
    visa_origin = Oidc::AcmeServiceOrigin.from_configured_host(
      Rails.configuration.x.boot_config.fetch(:hosts).visa_service.host, default_scheme: "https",
    )
    endpoint = "#{visa_origin.origin}/discovered-revoke"
    request_assertions = []
    calls = 0
    stubs =
      Faraday::Adapter::Test::Stubs.new do |stub|
        stub.post(endpoint) do |request|
          calls += 1
          request_assertions << URI.decode_www_form(request.body).to_h.fetch("client_assertion")
          raise Faraday::ConnectionFailed, "transient test failure" if calls == 1

          [200, { "Content-Type" => "application/json" }, "{}"]
        end
      end
    assertion_number = 0
    assertion_issuer =
      lambda do |client_id:, issuer_origin:|
        assert_equal "base-app-ww", client_id
        assert_equal visa_origin, issuer_origin
        assertion_number += 1
        "test-client-assertion-#{assertion_number}"
      end

    OidcClientAssertionJwt.stub(:issue, assertion_issuer) do
      OidcOpDiscoveryClient.stub(:endpoint, endpoint) do
        stub_outbound_http(stubs) do
          result = OidcOpRevocationClient.revoke(
            token: "bound-refresh-token", client_id: APP_CLIENT_ID, origin: visa_origin,
          )

          assert_predicate result, :success?
        end
      end
    end
    stubs.verify_stubbed_calls

    assert_equal 2, calls
    assert_equal ["test-client-assertion-1", "test-client-assertion-2"], request_assertions
  end

  test "an unregistered token endpoint authentication method raises" do
    client = UnsupportedClient.new(
      client_id: "base-app-ww", resource_type: "client", registered_token_endpoint_auth_method: "none",
    )

    OidcClientRegistry.stub(:find!, client) do
      assert_raises(OidcOpRevocationClient::UnsupportedAuthenticationMethod) do
        OidcOpRevocationClient.revoke(
          token: "bound-refresh-token", client_id: APP_CLIENT_ID,
          origin: Oidc::AcmeServiceOrigin.from_configured_host(
            Rails.configuration.x.boot_config.fetch(:hosts).visa_service.host, default_scheme: "https",
          ),
        )
      end
    end
  end
end

# frozen_string_literal: true

require "test_helper"

class OidcOpDiscoveryClientTest < ActiveSupport::TestCase
  self.fixture_table_names = []

  {
    "mismatched issuer" => { issuer: "https://other.example.test" },
    "cross-origin token endpoint" => { token_endpoint: "https://other.example.test/oauth/token" },
    "insecure token endpoint" => { token_endpoint: "http://visa.example.test/oauth/token" },
    "cross-realm logout endpoint" => { end_session_endpoint: "https://visa-other.example.test/oidc/logout" },
    "logout endpoint with a different port" => { end_session_endpoint: "https://visa.example.test:8443/oidc/logout" },
  }.each do |description, overrides|
    test "rejects discovery with a #{description}" do
      issuer = "https://visa.example.test"
      stubs =
        Faraday::Adapter::Test::Stubs.new do |stub|
          stub.get("/.well-known/openid-configuration") do
            document = {
              issuer:,
              authorization_endpoint: "#{issuer}/oauth/authorize",
              pushed_authorization_request_endpoint: "#{issuer}/oauth/par",
              token_endpoint: "#{issuer}/oauth/token",
              jwks_uri: "#{issuer}/jwks",
              end_session_endpoint: "#{issuer}/oidc/logout",
            }
            [200, {}, JSON.generate(document.merge(overrides))]
          end
        end
      connection = Faraday.new(url: issuer) { |builder| builder.adapter(:test, stubs) }

      OutboundHttp::Connection.stub(:build, connection) do
        assert_raises(Oidc::AcmeServiceOrigin::ConfigurationUnavailable) do
          TestSupport::OutboundHttpGuard.allow { OidcOpDiscoveryClient.new(issuer).fetch }
        end
      end
      stubs.verify_stubbed_calls
    end
  end

  test "Discovery retries failures and expires a successful cached document" do
    issuer = "https://visa-cache.example.test"
    token_url = "#{issuer}/oauth/token"
    discovery_path = "/.well-known/openid-configuration"
    document = {
      issuer:,
      authorization_endpoint: "#{issuer}/oauth/authorize",
      pushed_authorization_request_endpoint: "#{issuer}/oauth/par",
      token_endpoint: token_url,
      jwks_uri: "#{issuer}/jwks",
      end_session_endpoint: "#{issuer}/oidc/logout",
    }
    stubs =
      Faraday::Adapter::Test::Stubs.new do |stub|
        stub.get(discovery_path) { [503, {}, ""] }
        stub.get(discovery_path) { [200, {}, JSON.generate(document)] }
        stub.get(discovery_path) do
          [200, {}, JSON.generate(document.merge(token_endpoint: "#{issuer}/new-token"))]
        end
      end
    connection = Faraday.new(url: issuer) { |builder| builder.adapter(:test, stubs) }

    OutboundHttp::Connection.stub(:build, connection) do
      TestSupport::OutboundHttpGuard.allow do
        assert_raises(Oidc::AcmeServiceOrigin::ConfigurationUnavailable) do
          OidcOpDiscoveryClient.endpoint(issuer:, name: "token_endpoint")
        end
        assert_equal token_url, OidcOpDiscoveryClient.endpoint(issuer:, name: "token_endpoint")
        travel(4.minutes) do
          assert_equal token_url, OidcOpDiscoveryClient.endpoint(issuer:, name: "token_endpoint")
        end
        travel(5.minutes + 1.second) do
          assert_equal "#{issuer}/new-token", OidcOpDiscoveryClient.endpoint(issuer:, name: "token_endpoint")
        end
      end
    end
    stubs.verify_stubbed_calls
  ensure
    OidcOpDiscoveryClient::CACHE.delete(issuer)
  end
end

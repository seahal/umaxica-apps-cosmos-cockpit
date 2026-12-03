# typed: false
# frozen_string_literal: true

require "test_helper"

module Oidc
  class AcmeServiceOriginTest < ActiveSupport::TestCase
    test "uses discovered endpoints until the cache expires and refuses an unavailable refresh" do
      issuer = "https://visa-discovery.example.test"
      origin = AcmeServiceOrigin.from(issuer, default_scheme: "https")
      document = {
        issuer:,
        authorization_endpoint: "#{issuer}/discovered-authorization",
        pushed_authorization_request_endpoint: "#{issuer}/discovered-par",
        token_endpoint: "#{issuer}/discovered-token",
        jwks_uri: "#{issuer}/discovered-keys",
        end_session_endpoint: "#{issuer}/discovered-logout",
        revocation_endpoint: "#{issuer}/discovered-revocation",
      }
      requests = 0
      stubs =
        Faraday::Adapter::Test::Stubs.new do |stub|
          stub.get("/.well-known/openid-configuration") do
            requests += 1
            (requests == 1) ? [200, {}, JSON.generate(document)] : [503, {}, ""]
          end
        end
      connection = Faraday.new(url: issuer) { |builder| builder.adapter(:test, stubs) }

      TestSupport::OutboundHttpGuard.allow do
        OutboundHttp::Connection.stub(:build, connection) do
          assert_equal "#{issuer}/discovered-authorization?client_id=base-app-ww",
                       origin.authorization_endpoint(query: { client_id: "base-app-ww" })
          assert_equal document.fetch(:pushed_authorization_request_endpoint),
                       origin.pushed_authorization_request_endpoint
          assert_equal document.fetch(:token_endpoint), origin.token_endpoint
          assert_equal document.fetch(:jwks_uri), origin.jwks_uri
          assert_equal document.fetch(:end_session_endpoint), origin.end_session_endpoint
          assert_equal document.fetch(:revocation_endpoint), origin.revocation_endpoint
          assert_equal 1, requests
          travel 5.minutes + 1.second do
            assert_raises(AcmeServiceOrigin::ConfigurationUnavailable) { origin.token_endpoint }
          end
        end
      end

      assert_equal 2, requests
      stubs.verify_stubbed_calls
    end

    test "does not cache an invalid issuer or an endpoint outside the Visa HTTPS origin" do
      issuer = "https://visa-invalid-discovery.example.test"
      origin = AcmeServiceOrigin.from(issuer, default_scheme: "https")
      document = {
        issuer:,
        authorization_endpoint: "#{issuer}/authorize",
        pushed_authorization_request_endpoint: "#{issuer}/par",
        token_endpoint: "#{issuer}/token",
        jwks_uri: "#{issuer}/keys",
        end_session_endpoint: "#{issuer}/logout",
      }
      variants = [
        document.merge(issuer: "#{issuer}/"),
        document.except(:authorization_endpoint),
        document.merge(authorization_endpoint: "https://other.example.test/authorize"),
        document.merge(token_endpoint: "https://other.example.test/token"),
        document.merge(token_endpoint: "#{issuer}:8443/token"),
        document.merge(token_endpoint: "http://visa-invalid-discovery.example.test/token"),
        document.except(:end_session_endpoint),
        document,
      ]
      stubs =
        Faraday::Adapter::Test::Stubs.new do |stub|
          variants.each do |variant|
            stub.get("/.well-known/openid-configuration") { [200, {}, JSON.generate(variant)] }
          end
        end
      connection = Faraday.new(url: issuer) { |builder| builder.adapter(:test, stubs) }

      TestSupport::OutboundHttpGuard.allow do
        OutboundHttp::Connection.stub(:build, connection) do
          7.times { assert_raises(AcmeServiceOrigin::ConfigurationUnavailable) { origin.token_endpoint } }

          assert_equal document.fetch(:token_endpoint), origin.token_endpoint
          assert_raises(AcmeServiceOrigin::ConfigurationUnavailable) { origin.revocation_endpoint }
        end
      end
      stubs.verify_stubbed_calls
    end

    test "treats origins with the same configured components as equal values" do
      origin = AcmeServiceOrigin.from("visa.umaxica.app", default_scheme: "https")
      equivalent = AcmeServiceOrigin.from("https://visa.umaxica.app:443", default_scheme: "http")

      assert_equal origin, equivalent
      assert_equal origin.hash, equivalent.hash
      assert_equal 1, Set.new([origin, equivalent]).size
    end

    test "preserves local OP ports and rejects paths, query strings and non-HTTP schemes" do
      local = AcmeServiceOrigin.from("http://visa.app.localhost:3001", default_scheme: "https")

      assert_equal "http://visa.app.localhost:3001", local.origin
      assert_raises(AcmeServiceOrigin::ConfigurationUnavailable) { local.authorization_endpoint }
      assert_raises(ArgumentError) { AcmeServiceOrigin.from("https://example.test/path", default_scheme: "https") }
      assert_raises(ArgumentError) { AcmeServiceOrigin.from("https://example.test?x=1", default_scheme: "https") }
      assert_raises(ArgumentError) { AcmeServiceOrigin.from("javascript:alert(1)", default_scheme: "https") }
    end

    test "requires a configured OP host and rejects an invalid configured origin" do
      assert_raises(AcmeServiceOrigin::ConfigurationUnavailable) do
        AcmeServiceOrigin.from_configured_host(nil, default_scheme: "https")
      end
      assert_raises(AcmeServiceOrigin::ConfigurationUnavailable) do
        AcmeServiceOrigin.from_configured_host("visa.umaxica.app/path", default_scheme: "https")
      end
    end
  end
end

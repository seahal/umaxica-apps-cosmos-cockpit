# frozen_string_literal: true

require "test_helper"

class BaseFapiVisaClientTest < ActiveSupport::TestCase
  { app: "base-app-ww", org: "base-org-ww" }.each do |realm, client_id|
    test "refresh sends the #{realm} assertion and fresh DPoP proofs and distinguishes invalid grants from an outage" do
      origin = Oidc::AcmeServiceOrigin.from("https://visa-refresh-#{realm}.example.test", default_scheme: "https")
      client = BaseFapiVisaClient.new(origin:, realm:)
      deadline = Time.utc(2026, 11, 20)
      refresh_token = "fixture-rp-refresh"
      nonce = "n" * 43
      proofs = []
      assertions = []
      stubs =
        Faraday::Adapter::Test::Stubs.new do |stub|
          [
            [400, { "DPoP-Nonce" => nonce }, { error: "use_dpop_nonce" }],
            [200, {}, { access_token: "access", token_type: "DPoP", expires_in: 299 }],
            [400, {}, { error: "invalid_grant" }],
            [401, {}, { error: "invalid_client" }],
            [503, {}, { error: "temporarily_unavailable" }],
            [200, {}, { access_token: "access", token_type: "Bearer", expires_in: 299 }],
            [200, {}, { access_token: "access", token_type: "DPoP", expires_in: 301 }],
          ].each do |status, headers, body|
            stub.post("/discovered-token") do |request|
              fields = URI.decode_www_form(request.body).to_h
              assertion, = JWT.decode(fields.fetch("client_assertion"), nil, false)
              proof = request.request_headers.fetch("DPoP")
              _, header = JWT.decode(proof, nil, false)
              public_key = JWT::JWK.import(header.fetch("jwk")).public_key
              claims, = JWT.decode(proof, public_key, true, algorithms: ["PS256"])
              proofs << claims
              assertions << assertion

              assert_equal [client_id, "refresh_token", refresh_token],
                           fields.values_at("client_id", "grant_type", "refresh_token")
              assert_equal [client_id, client_id, origin.origin], assertion.values_at("iss", "sub", "aud")
              assert_equal ["POST", "#{origin.origin}/discovered-token"], claims.values_at("htm", "htu")
              [status, headers, JSON.generate(body)]
            end
          end
        end
      connection =
        Faraday.new(url: origin.origin) do |builder|
          builder.request(:url_encoded)
          builder.adapter(:test, stubs)
        end
      fields = { refresh_token:, started_at: deadline }

      OidcOpDiscoveryClient.stub(:endpoint, "#{origin.origin}/discovered-token") do
        OutboundHttp::Connection.stub(:build, connection) do
          TestSupport::OutboundHttpGuard.allow do
            refreshed = client.refresh(**fields)

            assert_equal :renewed, refreshed.outcome
            assert_equal 299, refreshed.access_lifetime
            assert_equal [nil, nonce], proofs.map { |proof| proof["nonce"] }
            assert_equal [2, 2], [proofs, assertions].map { |entries| entries.pluck("jti").uniq.size }
            assert_equal :invalid_grant, client.refresh(**fields).outcome
            4.times do
              failure = assert_raises(BaseFapiVisaClient::ExchangeFailed) { client.refresh(**fields) }
              assert_not_includes failure.message, refresh_token
            end
          end
        end
      end
      stubs.verify_stubbed_calls
    end

    test "activation keeps the revision numeric and binds the request to Visa for #{realm}" do
      origin = Oidc::AcmeServiceOrigin.from("https://visa-#{realm}.example.test", default_scheme: "https")
      client = BaseFapiVisaClient.new(origin:, realm:)
      sender = client.sender
      reservation = PublicId.generate
      completion = PublicId.generate
      payload = { "reservation" => reservation, "completion" => completion, "outcome" => "activated" }
      path = "/oauth/base_sign_in/activation"
      stubs =
        Faraday::Adapter::Test::Stubs.new do |stub|
          stub.post(path) do |request|
            assert_equal "application/json", request.request_headers.fetch("Content-Type")
            assert_equal payload.except("outcome").merge("revision" => 0, "client_id" => client_id),
                         JSON.parse(request.body)
            assertion = request.request_headers.fetch("X-Client-Assertion")
            key = JitSecurityJwtKeyring.public_key_for(sender.version)
            claims, = JWT.decode(assertion, key, true, algorithms: ["PS256"])

            assert_equal [origin.origin, client_id], claims.values_at("aud", "iss")
            proof = request.request_headers.fetch("DPoP")
            bound, = JWT.decode(proof, key, true, algorithms: ["PS256"])

            assert_equal ["POST", "#{origin.origin}#{path}"], bound.values_at("htm", "htu")
            [200, {}, JSON.generate(payload)]
          end
        end
      connection =
        Faraday.new(url: origin.origin) do |builder|
          builder.request(:url_encoded)
          builder.adapter(:test, stubs)
        end

      OutboundHttp::Connection.stub(:build, connection) do
        TestSupport::OutboundHttpGuard.allow do
          assert_equal payload, client.activate_reservation(reservation:, completion:, revision: 0, sender:)
        end
      end
      stubs.verify_stubbed_calls
    end

    test "PAR uses the matching signed client identity and minimal authorization URL for #{realm}" do
      origin = Oidc::AcmeServiceOrigin.from("https://visa-#{realm}.example.test", default_scheme: "https")
      client = BaseFapiVisaClient.new(origin:, realm:)
      sender = client.sender
      redirect_uri = "https://base.example.test/oidc/callback"
      reference = "urn:ietf:params:oauth:request_uri:#{"a" * 43}"
      stubs =
        Faraday::Adapter::Test::Stubs.new do |stub|
          stub.get("/.well-known/openid-configuration") do
            [200, {}, JSON.generate(
              issuer: origin.origin,
              authorization_endpoint: "#{origin.origin}/discovered-authorization",
              pushed_authorization_request_endpoint: "#{origin.origin}/discovered-par",
              token_endpoint: "#{origin.origin}/discovered-token",
              jwks_uri: "#{origin.origin}/.well-known/jwks.json",
              end_session_endpoint: "#{origin.origin}/oidc/logout",
            ),]
          end
          stub.post("/discovered-par") do |request|
            fields = URI.decode_www_form(request.body).to_h
            public_key = JitSecurityJwtKeyring.public_key_for(sender.version)
            assertion, header = JWT.decode(fields.fetch("client_assertion"), public_key, true, algorithms: ["PS256"])
            expected_kid = (realm == :org) ? "#{sender.version}-base-org-ww" : sender.version

            assert_equal expected_kid, header.fetch("kid")

            assert_equal origin.origin, assertion.fetch("aud")
            assert_equal client_id, assertion.fetch("iss")
            assert_equal client_id, assertion.fetch("sub")
            assert_not assertion.key?("typ")
            assert_equal client_id, fields.fetch("client_id")
            assert_equal redirect_uri, fields.fetch("redirect_uri")
            assert_equal "code", fields.fetch("response_type")
            assert_equal "S256", fields.fetch("code_challenge_method")
            assert_equal sender.thumbprint, fields.fetch("dpop_jkt")
            assert_not fields.key?("prompt")
            assert_not fields.key?("claims")
            [201, {}, JSON.generate(request_uri: reference, expires_in: 59)]
          end
        end
      connection =
        Faraday.new(url: origin.origin) do |builder|
          builder.request(:url_encoded)
          builder.adapter(:test, stubs)
        end

      location =
        OutboundHttp::Connection.stub(:build, connection) do
          TestSupport::OutboundHttpGuard.allow do
            client.push(redirect_uri:, state: "state", nonce: "nonce", challenge: "c" * 43, sender:, prompt: nil)
          end
        end

      assert_equal "#{origin.origin}/discovered-authorization", location.split("?").first
      assert_equal(
        { "client_id" => client_id, "request_uri" => reference },
        URI.decode_www_form(URI.parse(location).query).to_h,
      )
      stubs.verify_stubbed_calls
    end
  end

  test "PAR distinguishes throttling, server errors, and timeout from protocol refusals" do
    origin = Oidc::AcmeServiceOrigin.from("https://visa-par-failure.example.test", default_scheme: "https")
    client = BaseFapiVisaClient.new(origin:, realm: :app)
    cases = {
      428 => BaseFapiVisaClient::ExchangeFailed,
      429 => BaseFapiVisaClient::Unavailable,
      430 => BaseFapiVisaClient::ExchangeFailed,
      499 => BaseFapiVisaClient::ExchangeFailed,
      500 => BaseFapiVisaClient::Unavailable,
      599 => BaseFapiVisaClient::Unavailable,
    }
    stubs =
      Faraday::Adapter::Test::Stubs.new do |stub|
        cases.each_key do |status|
          stub.post("/oauth/par") { [status, {}, '{"error":"invalid_request"}'] }
        end
        stub.post("/oauth/par") { raise Faraday::TimeoutError }
      end
    connection =
      Faraday.new do |builder|
        builder.request(:url_encoded)
        builder.adapter(:test, stubs)
      end
    arguments = {
      redirect_uri: "https://base.example.test/oidc/callback",
      state: "state",
      nonce: "nonce",
      challenge: "challenge",
      sender: client.sender,
      prompt: nil,
    }

    OidcOpDiscoveryClient.stub(:endpoint, "#{origin.origin}/oauth/par") do
      OutboundHttp::Connection.stub(:build, connection) do
        TestSupport::OutboundHttpGuard.allow do
          # 599 is the highest HTTP status in the 5xx class. 600 is outside the HTTP status range.
          cases.each do |status, expected|
            failure = assert_raises(BaseFapiVisaClient::ExchangeFailed) { client.push(**arguments) }
            assert_instance_of expected, failure, "PAR HTTP #{status}"
          end
          assert_raises(BaseFapiVisaClient::Unavailable) { client.push(**arguments) }
        end
      end
    end
    stubs.verify_stubbed_calls
  end

  test "code redemption retries the nonce challenge once with a fresh PS256 proof and client assertion" do
    origin = Oidc::AcmeServiceOrigin.from("https://visa-code.example.test", default_scheme: "https")
    client = BaseFapiVisaClient.new(origin:, realm: :app)
    sender = client.sender
    nonce = "n" * 43
    requests = []
    stubs = Faraday::Adapter::Test::Stubs.new
    stubs.get("/.well-known/openid-configuration") do
      [200, {}, JSON.generate(
        issuer: origin.origin,
        authorization_endpoint: "#{origin.origin}/discovered-authorization",
        pushed_authorization_request_endpoint: "#{origin.origin}/discovered-par",
        token_endpoint: "#{origin.origin}/discovered-token",
        jwks_uri: "#{origin.origin}/.well-known/jwks.json",
        end_session_endpoint: "#{origin.origin}/oidc/logout",
      ),]
    end
    [400, 200].each do |status|
      stubs.post("/discovered-token") do |request|
        fields = URI.decode_www_form(request.body).to_h
        proof = request.request_headers.fetch("DPoP")
        _, header = JWT.decode(proof, nil, false)
        public_key = JWT::JWK.import(header.fetch("jwk")).public_key
        claims, = JWT.decode(proof, public_key, true, algorithms: ["PS256"])
        assertion, = JWT.decode(fields.fetch("client_assertion"), nil, false)
        requests << [claims.fetch("jti"), assertion.fetch("jti")]

        assert_equal "dpop+jwt", header.fetch("typ")
        assert_equal %w(e kty n), header.fetch("jwk").keys.sort
        assert_equal "#{origin.origin}/discovered-token", claims.fetch("htu")
        assert_equal "POST", claims.fetch("htm")
        assert_equal "verifier", fields.fetch("code_verifier")
        if status == 400
          assert_not claims.key?("nonce")
          [400, { "DPoP-Nonce" => nonce }, '{"error":"use_dpop_nonce"}']
        else
          assert_equal nonce, claims.fetch("nonce")
          [200, {}, '{"token_type":"DPoP","access_token":"access","id_token":"identity"}']
        end
      end
    end
    connection =
      Faraday.new(url: origin.origin) do |builder|
        builder.request(:url_encoded)
        builder.adapter(:test, stubs)
      end

    redirect_uri = "https://base.example.test/oidc/callback"
    result =
      OutboundHttp::Connection.stub(:build, connection) do
        TestSupport::OutboundHttpGuard.allow do
          client.redeem(code: "code", redirect_uri:, verifier: "verifier", sender:)
        end
      end

    assert_equal "identity", result.id_token
    assert_nil result.refresh_credential
    assert_equal 2, requests.length
    assert_equal [2, 2], requests.transpose.map { |values| values.uniq.size }
    stubs.verify_stubbed_calls
  end

  test "code redemption captures a valid optional refresh pair and refuses malformed pairs" do
    issuer = "https://visa-refresh-response.example.test"
    origin = Oidc::AcmeServiceOrigin.from(issuer, default_scheme: "https")
    client = BaseFapiVisaClient.new(origin:, realm: :app)
    sender = client.sender
    refresh_token = "private-test-refresh"
    max_ttl = SecurityTokenLifetimes::CLIENT_REFRESH_TOKEN_TTL.to_i
    token_fields = { token_type: "DPoP", access_token: "access", id_token: "identity" }
    variants = [
      { refresh_token: },
      { refresh_token_expires_in: 60 },
      { refresh_token: nil, refresh_token_expires_in: 60 },
      { refresh_token: "   ", refresh_token_expires_in: 60 },
      { refresh_token:, refresh_token_expires_in: "60" },
      { refresh_token:, refresh_token_expires_in: 0 },
      { refresh_token:, refresh_token_expires_in: max_ttl + 1 },
    ]
    stubs =
      Faraday::Adapter::Test::Stubs.new do |stub|
        [
          { refresh_token:, refresh_token_expires_in: 1 },
          { refresh_token:, refresh_token_expires_in: max_ttl },
          *variants,
        ].each do |fields|
          stub.post("/token") { [200, {}, JSON.generate(token_fields.merge(fields))] }
        end
      end
    connection =
      Faraday.new(url: issuer) do |builder|
        builder.request(:url_encoded)
        builder.adapter(:test, stubs)
      end
    args = { code: "code", redirect_uri: "https://base.example.test/oidc/callback", verifier: "verifier", sender: }
    now = Time.utc(2026, 11, 20)

    travel_to(now) do
      OidcOpDiscoveryClient.stub(:endpoint, "#{issuer}/token") do
        OutboundHttp::Connection.stub(:build, connection) do
          TestSupport::OutboundHttpGuard.allow do
            [1, max_ttl].each do |lifetime|
              result = client.redeem(**args)

              assert_equal "identity", result.id_token
              assert_equal refresh_token, result.refresh_credential.token
              assert_equal now + lifetime.seconds, result.refresh_credential.expires_at
              assert_not_includes result.inspect, refresh_token
              assert_not_includes result.refresh_credential.to_s, refresh_token
              assert_equal "[FILTERED]", result.refresh_credential.as_json
            end
            variants.each do
              error = assert_raises(BaseFapiVisaClient::ExchangeFailed) { client.redeem(**args) }
              assert_not_includes error.message, refresh_token
            end
          end
        end
      end
    end
    stubs.verify_stubbed_calls
  end

  { app: "base-app-ww", org: "base-org-ww" }.each do |realm, client_id|
    test "#{realm} signs the logout status request and rejects a contradictory result" do
      issuer = "https://visa-#{realm}.example.test"
      origin = Oidc::AcmeServiceOrigin.from(issuer, default_scheme: "https")
      client = BaseFapiVisaClient.new(origin:, realm:)
      sid = PublicId.generate
      state = SecureRandom.urlsafe_base64(32)
      stubs =
        Faraday::Adapter::Test::Stubs.new do |stub|
          stub.post("/oidc/session_status") do |request|
            fields = URI.decode_www_form(request.body).to_h
            public_key = JitSecurityJwtKeyring.public_key_for(client.sender.version)
            assertion, = JWT.decode(fields.fetch("client_assertion"), public_key, true, algorithms: ["PS256"])

            assert_equal issuer, assertion.fetch("aud")
            assert_equal client_id, assertion.fetch("sub")
            assert_equal client_id, fields.fetch("client_id")
            assert_equal sid, fields.fetch("sid")
            assert_equal state, fields.fetch("state")
            [200, {}, JSON.generate(active: true, outcome: "cancelled")]
          end
          stub.post("/oidc/session_status") { [200, {}, JSON.generate(active: true, outcome: "stopped")] }
        end
      connection =
        Faraday.new(url: issuer) do |builder|
          builder.request(:url_encoded)
          builder.adapter(:test, stubs)
        end

      OutboundHttp::Connection.stub(:build, connection) do
        TestSupport::OutboundHttpGuard.allow do
          assert_equal BaseFapiVisaClient::LogoutStatus.new(active: true, outcome: "cancelled"),
                       client.logout_status(sid:, state:)
          assert_raises(BaseFapiVisaClient::ExchangeFailed) { client.logout_status(sid:, state:) }
        end
      end
      stubs.verify_stubbed_calls
    end
  end
end

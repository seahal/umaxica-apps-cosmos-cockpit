# frozen_string_literal: true

require "test_helper"

class BaseFapiLoginExchangeOperationTest < ActiveSupport::TestCase
  { app: [RpLoginAttempt, "client"], org: [RpBaseOrgLoginAttempt, "operator"] }.each do |realm, (model, actor)|
    test "only the bound callback claims the exchange and verifies the signed Visa token for #{realm}" do
      origin = Oidc::AcmeServiceOrigin.from("https://visa.example.test", default_scheme: "https")
      visa = BaseFapiVisaClient.new(origin:, realm:)
      redirect_uri = "https://base.example.test/oidc/callback"
      handle = SecureRandom.urlsafe_base64(32)
      state = SecureRandom.urlsafe_base64(32)
      sender = visa.sender
      nonce = "original-nonce"
      now = Time.current
      attempt = model.create!(
        handle_digest: RpLoginAttempt.handle_digest!(handle), state_digest: Digest::SHA256.digest(state),
        client_id: model::CLIENT_ID, issuer: origin.origin, nonce:, verifier: "v" * 43,
        sender_key_version: sender.version, dpop_jkt: sender.thumbprint, return_path: "/dashboard",
        status: "pending", expires_at: now + 30.minutes,
      )
      key = JitSecurityJwtKeyring.private_key_for_active
      subject = (realm == :org) ? Operator.generate_public_id : PublicId.generate
      token = JWT.encode(
        {
          iss: origin.origin,
          sub: subject,
          aud: [model::CLIENT_ID],
          exp: now.to_i + 300,
          iat: now.to_i,
          nbf: now.to_i,
          auth_time: now.to_i,
          nonce:,
          jti: SecureRandom.uuid,
          sid: PublicId.generate,
          acr: "aal2",
          amr: ["passkey"],
          typ: "id-token+jwt",
          act: actor,
        }.merge((realm == :app) ? { authentication_epoch: 0 } : {}),
        key, "PS256", { typ: "id-token+jwt", kid: "visa-key" },
      )
      lookup = Minitest::Mock.new
      lookup.expect(
        :lookup, OidcOpJwksClient::Lookup.new(status: :found, key: key.public_key, reason: nil),
        ["visa-key"],
      )
      callback = { handle:, state:, issuer: origin.origin, code: "c" * 43, error: nil, active_session_id: nil }

      BaseFapiVisaClient.stub(:new, visa) do
        operation = BaseFapiLoginExchangeOperation.new(origin:, redirect_uri:, realm:)

        assert_equal :interrupted, operation.call(**callback.merge(handle: SecureRandom.urlsafe_base64(32))).outcome
        assert_equal :interrupted, operation.call(**callback.merge(issuer: "https://other.example.test")).outcome
        assert_equal :interrupted, operation.call(**callback.merge(active_session_id: 42)).outcome
        assert_equal :interrupted, operation.call(**callback.merge(error: "access_denied")).outcome
        assert_equal :interrupted, operation.call(**callback.merge(code: nil)).outcome
        other_realm = (realm == :app) ? :org : :app
        other_operation = BaseFapiLoginExchangeOperation.new(origin:, redirect_uri:, realm: other_realm)

        assert_equal :interrupted, other_operation.call(**callback).outcome
        assert_equal "pending", attempt.reload.status

        credential = BaseFapiVisaClient::RefreshCredential.new(
          token: "synthetic-refresh",
          expires_at: 5.minutes.from_now,
        )
        exchange =
          lambda do |**fields|
            assert_equal "v" * 43, fields.fetch(:verifier)
            assert_equal sender, fields.fetch(:sender)
            assert_equal :processing, operation.call(**callback).outcome
            BaseFapiVisaClient::Redemption.new(id_token: token, refresh_credential: credential)
          end
        visa.stub(:redeem, exchange) do
          OidcOpDiscoveryClient.stub(:endpoint, "#{origin.origin}/.well-known/jwks.json") do
            OidcOpJwksClient.stub(:for_jwks_uri, lookup) do
              result = operation.call(**callback)

              assert_equal :verified, result.outcome
              assert_equal attempt.id, result.attempt_id
              assert_equal subject, result.claims.fetch("sub")
              assert_same credential, result.refresh_credential
            end
          end
        end

        assert_mock lookup
      end
    end
  end

  { 3 => "failed", -1 => "expired" }.each do |seconds, terminal_status|
    test "a pending callback with #{seconds} seconds left ends as #{terminal_status} with no token HTTP" do
      origin = Oidc::AcmeServiceOrigin.from("https://visa.example.test", default_scheme: "https")
      handle = SecureRandom.urlsafe_base64(32)
      state = SecureRandom.urlsafe_base64(32)
      attempt = RpLoginAttempt.create!(
        handle_digest: RpLoginAttempt.handle_digest!(handle), state_digest: Digest::SHA256.digest(state),
        client_id: "base-app-ww", issuer: origin.origin, nonce: "nonce", verifier: "v" * 43,
        sender_key_version: "key", dpop_jkt: "j" * 43, return_path: "/dashboard",
        status: "pending", created_at: 10.seconds.ago, expires_at: RpLoginAttempt.database_now + seconds.seconds,
      )
      visa = BaseFapiVisaClient.new(origin:, realm: :app)
      result =
        BaseFapiVisaClient.stub(:new, visa) do
          visa.stub(:redeem, ->(**) { flunk("token endpoint must not be called") }) do
            BaseFapiLoginExchangeOperation.new(origin:, redirect_uri: "https://base.example.test/oidc/callback").call(
              handle:, state:, issuer: origin.origin, code: "c" * 43, error: nil, active_session_id: nil,
            )
          end
        end

      assert_equal :interrupted, result.outcome
      assert_equal terminal_status, attempt.reload.status
    end
  end

  test "a completed callback needs the exact live RP session even if request authentication found it earlier" do
    origin = Oidc::AcmeServiceOrigin.from("https://visa.example.test", default_scheme: "https")
    visa = BaseFapiVisaClient.new(origin:, realm: :app)
    handle = SecureRandom.urlsafe_base64(32)
    state = SecureRandom.urlsafe_base64(32)
    sender = visa.sender
    attempt = RpLoginAttempt.create!(
      handle_digest: RpLoginAttempt.handle_digest!(handle), state_digest: Digest::SHA256.digest(state),
      client_id: RpLoginAttempt::CLIENT_ID, issuer: origin.origin, nonce: "nonce", verifier: "v" * 43,
      sender_key_version: sender.version, dpop_jkt: sender.thumbprint, return_path: "/dashboard",
      status: "completed", expires_at: RpLoginAttempt.database_now + 30.minutes,
    )
    session = completed_rp_session(origin.origin)
    other_same_subject = completed_rp_session(origin.origin)
    RpLoginAttemptSession.create!(rp_login_attempt: attempt, rp_session: session)
    callback = {
      handle:, state:, issuer: origin.origin, code: "c" * 43, error: nil, active_session_id: session.id,
    }

    BaseFapiVisaClient.stub(:new, visa) do
      visa.stub(:redeem, ->(**) { flunk("duplicate callback must not reach Visa") }) do
        operation = BaseFapiLoginExchangeOperation.new(origin:, redirect_uri: "https://base.example.test/oidc/callback")

        assert_equal :already_completed, operation.call(**callback).outcome
        assert_equal :interrupted, operation.call(**callback.merge(active_session_id: nil)).outcome
        assert_equal :interrupted, operation.call(**callback.merge(active_session_id: other_same_subject.id)).outcome

        session.update!(absolute_expires_at: RpBaseAppSession.database_now)

        assert_equal :interrupted, operation.call(**callback).outcome

        session.update!(absolute_expires_at: 1.hour.from_now, revoked_at: RpBaseAppSession.database_now)

        assert_equal :interrupted, operation.call(**callback).outcome

        session.update!(revoked_at: nil)
        RpBaseAppOpSessionBinding.find(session.op_session_binding_id).update!(revoked_at: RpBaseAppSession.database_now)

        assert_equal :interrupted, operation.call(**callback).outcome
        assert_equal "completed", attempt.reload.status
      end
    end
  end

  private

  def completed_rp_session(issuer)
    digest = Digest::SHA256.hexdigest(SecureRandom.uuid)
    RpCallbackCommitter.call(
      cell: RpBaseAppSession::CELL, issuer:, subject: "same-fixture-subject", sid: PublicId.generate,
      absolute_expires_at: 1.hour.from_now, id_token_jti_digest: digest, id_token_expires_at: 2.minutes.from_now,
      authentication_evidence: {
        "acr" => "aal2", "amr" => ["passkey"], "auth_time" => Time.current.to_i, "id_token_jti_digest" => digest,
      },
    ).session
  end
  test "a failed exchange logs its reason without token material" do
    origin = Oidc::AcmeServiceOrigin.from("https://visa.example.test", default_scheme: "https")
    visa = BaseFapiVisaClient.new(origin:, realm: :app)
    failures = {
      "redemption_failed" => ->(**) { raise BaseFapiVisaClient::ExchangeFailed, "Visa refused the authorization code" },
      "id_token_rejected" => ->(**) {
        BaseFapiVisaClient::Redemption.new(id_token: "not-a-jwt", refresh_credential: nil)
      },
    }

    failures.each do |reason, redeem|
      handle = SecureRandom.urlsafe_base64(32)
      state = SecureRandom.urlsafe_base64(32)
      sender = visa.sender
      attempt = RpLoginAttempt.create!(
        handle_digest: RpLoginAttempt.handle_digest!(handle), state_digest: Digest::SHA256.digest(state),
        client_id: RpLoginAttempt::CLIENT_ID, issuer: origin.origin, nonce: "nonce", verifier: "v" * 43,
        sender_key_version: sender.version, dpop_jkt: sender.thumbprint, return_path: "/dashboard",
        status: "pending", expires_at: 30.minutes.from_now,
      )
      output = StringIO.new
      result =
        Rails.stub(:logger, ActiveSupport::Logger.new(output)) do
          BaseFapiVisaClient.stub(:new, visa) do
            visa.stub(:redeem, redeem) do
              OidcOpDiscoveryClient.stub(:endpoint, "#{origin.origin}/.well-known/jwks.json") do
                OidcOpJwksClient.stub(:for_jwks_uri, Object.new) do
                  BaseFapiLoginExchangeOperation.new(origin:, redirect_uri: "https://base.example.test/oidc/callback").call(
                    handle:, state:, issuer: origin.origin, code: "c" * 43, error: nil, active_session_id: nil,
                  )
                end
              end
            end
          end
        end

      assert_equal :interrupted, result.outcome
      assert_equal "failed", attempt.reload.status
      event = JSON.parse(output.string.lines.grep(/login_exchange_failed/).sole)

      assert_equal reason, event.dig("data", "reason")
      assert_not_includes output.string, "c" * 43
      assert_not_includes output.string, "not-a-jwt"
    end
  end
end

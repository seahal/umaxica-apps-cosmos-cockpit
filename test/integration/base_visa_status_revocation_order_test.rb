# frozen_string_literal: true

require "test_helper"

class BaseVisaStatusRevocationOrderTest < ActionDispatch::IntegrationTest
  test "an App refresh racing confirmed withdrawal is rejected and its replacement credential is destroyed" do
    hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    host! hosts.base_service.host
    https!
    origin = Oidc::AcmeServiceOrigin.from_configured_host(hosts.visa_service.host, default_scheme: "https")
    now = RpBaseAppSession.database_now
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    jti_digest = Digest::SHA256.hexdigest(SecureRandom.uuid)
    committed = RpCallbackCommitter.call(
      cell: RpBaseAppSession::CELL, issuer: origin.origin, sid: PublicId.generate, subject: actor.public_id,
      absolute_expires_at: now + 1.hour, id_token_expires_at: now + 2.minutes, id_token_jti_digest: jti_digest,
      authentication_evidence: {
        "acr" => "aal1",
        "amr" => ["passkey"],
        "auth_time" => now.to_i,
        "id_token_jti_digest" => jti_digest,
      },
    )

    assert_predicate committed, :success?

    session = committed.session
    session.update!(visa_status_valid_until: now)
    RpBaseAppSessionRefreshToken.create!(
      rp_session: session, refresh_token: "before-withdrawal", refresh_expires_at: now + 1.hour,
    )
    cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = session.public_id
    renew_during_withdrawal =
      lambda do |**request|
        assert_equal "before-withdrawal", request.fetch(:refresh_token)
        actor.with_lock do
          confirmed_at = Client.database_now
          deadline = confirmed_at + ClientWithdrawalConfirmation::ACCESS_WINDOW_SECONDS
          flow = ClientWithdrawalFlow.create!(client: actor, status_id: ClientWithdrawalFlowStatus::DISCARDED)
          ClientWithdrawalConfirmation.create!(
            client: actor, client_withdrawal_flow: flow, cause: "self", confirmed_at:, access_deadline_at: deadline,
            recovery_available_at: confirmed_at + 1.hour.to_i,
            early_termination_available_at: confirmed_at + 7.days.to_i,
          )
          actor.update!(
            withdrawal_started_at: confirmed_at, deactivated_at: confirmed_at,
            discard_at: confirmed_at, purge_eligible_at: deadline,
          )
          IdentityAuthenticationStopRecorder.call(actor:, reason: "withdrawal_suspend")
        end
        replacement = BaseFapiVisaClient::RefreshCredential.new(
          token: "after-withdrawal", expires_at: now + 1.hour,
        )
        BaseFapiVisaClient::RefreshResult.new(outcome: :renewed, access_lifetime: 45, refresh_credential: replacement)
      end
    visa = BaseFapiVisaClient.new(origin:, realm: :app)
    visa.stub(:refresh, renew_during_withdrawal) do
      BaseFapiVisaClient.stub(:new, visa) { get "/dashboard?ri=jp" }
    end

    assert_response :unauthorized
    assert_nil response.location
    assert_predicate session.reload.revoked_at, :present?
    assert_not RpBaseAppSessionRefreshToken.exists?(rp_session: session)
    assert_equal "", cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
  end

  {
    app: ["PUBLIC_BASE_SERVICE_URL", Client, RpBaseAppSession, RpBaseAppOpSessionTombstone],
    org: ["PUBLIC_BASE_STAFF_URL", Operator, RpBaseOrgSession, RpBaseOrgOpSessionTombstone],
  }.each do |realm, (host_config, account_model, session_model, tombstone_model)|
    test "#{realm} a stop committed during a periodic Visa recheck wins over the earlier positive answer" do
      host! ENV.fetch(host_config)
      https!
      cell = session_model::CELL
      now = session_model.database_now
      hosts = Rails.configuration.x.boot_config.fetch(:hosts)
      visa_host = (realm == :app) ? hosts.visa_service.host : hosts.visa_staff.host
      origin = Oidc::AcmeServiceOrigin.from_configured_host(visa_host, default_scheme: "https")
      issuer = origin.origin
      sid = "stopped-during-confirmation-#{realm}"
      subject = account_model.first!.public_id
      digest = Digest::SHA256.hexdigest(sid)
      callback_fields = {
        cell:,
        issuer:,
        sid:,
        subject:,
        absolute_expires_at: now + 1.hour,
        id_token_expires_at: now + 2.minutes,
        authentication_evidence: {
          "acr" => "aal2",
          "amr" => ["webauthn"],
          "auth_time" => now.to_i,
          "id_token_jti_digest" => digest,
        },
        id_token_jti_digest: digest,
      }
      original = RpCallbackCommitter.call(**callback_fields)

      assert_predicate original, :success?
      session = original.session
      deadline = now
      refresh_class = (realm == :app) ? RpBaseAppSessionRefreshToken : RpBaseOrgSessionRefreshToken
      refresh_class.create!(rp_session: session, refresh_token: "fixture-refresh", refresh_expires_at: now + 1.hour)
      session.update!(visa_status_valid_until: deadline)
      cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = session.public_id
      logout = {
        "iss" => issuer,
        "aud" => [cell.client_id],
        "sid" => sid,
        "iat" => now.to_i,
        "exp" => (now + 2.minutes).to_i,
        "jti" => "logout-before-positive-status-#{realm}",
        "events" => { OidcOpLogoutTokenVerifier::EVENT => {} },
      }
      stop_before_reply =
        lambda do |**query|
          assert_equal "fixture-refresh", query.fetch(:refresh_token)
          assert_equal :revoked, RpCellSessionRevoker.call(cell:, payload: logout)
          BaseFapiVisaClient::RefreshResult.new(outcome: :renewed, access_lifetime: 45, refresh_credential: nil)
        end
      visa = BaseFapiVisaClient.new(origin:, realm:)

      visa.stub(:refresh, stop_before_reply) do
        BaseFapiVisaClient.stub(:new, visa) { get "/dashboard?ri=jp" }
      end

      assert_response :see_other
      assert_equal "/sign", URI.parse(response.location).path
      assert_not_predicate session.reload, :active?
      assert_equal deadline, session.visa_status_valid_until
      assert tombstone_model.exists?(issuer:, sid:)

      delayed_digest = Digest::SHA256.hexdigest("new-callback-after-stop-#{realm}")
      delayed_evidence = callback_fields.fetch(:authentication_evidence).merge("id_token_jti_digest" => delayed_digest)
      delayed_callback = RpCallbackCommitter.call(
        **callback_fields.merge(
          id_token_jti_digest: delayed_digest,
          authentication_evidence: delayed_evidence,
        ),
      )

      assert_equal :revoked, delayed_callback.outcome
      assert_nil delayed_callback.session

      fresh_sid = "reauthenticated-after-stop-#{realm}"
      fresh_digest = Digest::SHA256.hexdigest(fresh_sid)
      fresh_evidence = callback_fields.fetch(:authentication_evidence).merge("id_token_jti_digest" => fresh_digest)
      fresh_callback = RpCallbackCommitter.call(
        **callback_fields.merge(
          sid: fresh_sid,
          id_token_jti_digest: fresh_digest,
          authentication_evidence: fresh_evidence,
        ),
      )

      assert_equal :committed, fresh_callback.outcome
      assert_predicate fresh_callback.session, :active?
      assert_not_predicate session.reload, :active?
    end
  end
end

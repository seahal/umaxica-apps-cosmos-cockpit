# frozen_string_literal: true

require "test_helper"

class BaseFapiLoginFinalizerTest < ActiveSupport::TestCase
  VisaStatus =
    Struct.new(:sender, :active) do
      def session_valid_for(sid:) = (45 if active && sid.present?)
    end

  {
    app: [RpLoginAttempt, RpBaseAppSession, RpBaseAppOpSessionTombstone],
    org: [RpBaseOrgLoginAttempt, RpBaseOrgSession, RpBaseOrgOpSessionTombstone],
  }.each do |realm, (attempt_model, session_model, tombstone_model)|
    test "finalization creates one session and refuses repeated completion for #{realm}" do
      origin = Oidc::AcmeServiceOrigin.from("https://visa.example.test", default_scheme: "https")
      handle = SecureRandom.urlsafe_base64(32)
      sender = BaseFapiVisaClient.new(origin:, realm:).sender
      attempt = attempt_model.create!(
        handle_digest: attempt_model.handle_digest!(handle), state_digest: Digest::SHA256.digest("state"),
        client_id: attempt_model::CLIENT_ID, issuer: origin.origin, nonce: "nonce", verifier: "v" * 43,
        sender_key_version: sender.version, dpop_jkt: sender.thumbprint, return_path: "/dashboard",
        status: "exchanging", expires_at: attempt_model.database_now + 30.minutes,
      )
      actor = active_account(realm)
      now = Time.current.to_i
      exchange = BaseFapiLoginExchangeOperation::Result.new(
        outcome: :verified, attempt_id: attempt.id,
        claims: {
          "iss" => origin.origin,
          "sub" => actor.public_id,
          "authentication_epoch" => actor.authentication_epoch,
          "sid" => PublicId.generate,
          "jti" => SecureRandom.uuid,
          "auth_time" => now,
          "exp" => now + 300,
          "acr" => "aal2",
          "amr" => ["passkey"],
        },
      )

      visa = BaseFapiVisaClient.new(origin:, realm:)
      finalizer = BaseFapiLoginFinalizer.new(origin:, realm:, visa:)
      refresh_class = (realm == :app) ? RpBaseAppSessionRefreshToken : RpBaseOrgSessionRefreshToken
      refresh = BaseFapiVisaClient::RefreshCredential.new(
        token: "fixture-refresh", expires_at: Time.at(now).utc + 1.hour,
      )
      refresh_exchange = exchange.with(refresh_credential: refresh)
      failed_write = ->(**) { raise ActiveRecord::StatementInvalid, "refresh persistence failed" }

      refresh_class.stub(:create!, failed_write) do
        assert_no_difference [-> { session_model.count }, -> { refresh_class.count }] do
          assert_nil finalizer.call(exchange: refresh_exchange, handle:, session_public_id: nil)
        end
      end
      assert_equal "exchanging", attempt.reload.status

      attempted_status = ->(**) { flunk("sign-in queried Visa refresh") }
      result =
        visa.stub(:refresh, attempted_status) do
          finalizer.call(exchange:, handle:, session_public_id: nil)
        end

      assert_predicate result.session, :active?
      assert_not refresh_class.exists?(rp_session: result.session)
      assert_equal "/dashboard", result.return_path
      assert_equal "completed", attempt.reload.status
      assert_instance_of session_model, result.session
      chronicle_model, event_model =
        (realm == :app) ? [ClientChronicle, ClientChronicleEvent] : [OperatorChronicle, OperatorChronicleEvent]

      assert chronicle_model.exists?(subject_id: actor.id, event_id: event_model::LOGGED_IN)
      if realm == :app
        assert_equal result.session.id, RpLoginAttemptSession.find_by!(rp_login_attempt_id: attempt.id).rp_session_id
      end
      assert_no_difference "#{session_model.name}.count" do
        assert_nil finalizer.call(exchange:, handle:, session_public_id: nil)
      end

      assert_equal Time.at(exchange.claims.fetch("exp")).utc, result.session.visa_status_valid_until

      logout = {
        "iss" => origin.origin,
        "sid" => exchange.claims.fetch("sid"),
        "aud" => [attempt_model::CLIENT_ID],
        "iat" => now,
        "exp" => now + 300,
        "jti" => SecureRandom.uuid,
        "events" => { OidcOpLogoutTokenVerifier::EVENT => {} },
      }

      assert_equal :revoked, RpCellSessionRevoker.call(cell: session_model::CELL, payload: logout)
      assert_not_predicate result.session.reload, :active?
      assert tombstone_model.exists?(issuer: origin.origin, sid: logout.fetch("sid"))
    end

    test "expiry while acquiring the RP session locks rolls back finalization for #{realm}" do
      origin = Oidc::AcmeServiceOrigin.from("https://visa.example.test", default_scheme: "https")
      handle = SecureRandom.urlsafe_base64(32)
      sender = BaseFapiVisaClient.new(origin:, realm:).sender
      clock = attempt_model.database_now
      deadline = clock + 30.seconds
      attempt = attempt_model.create!(
        handle_digest: attempt_model.handle_digest!(handle), state_digest: Digest::SHA256.digest("state"),
        client_id: attempt_model::CLIENT_ID, issuer: origin.origin, nonce: "nonce", verifier: "v" * 43,
        sender_key_version: sender.version, dpop_jkt: sender.thumbprint, return_path: "/dashboard",
        status: "exchanging", expires_at: deadline,
      )
      actor = active_account(realm)
      exchange = BaseFapiLoginExchangeOperation::Result.new(
        outcome: :verified, attempt_id: attempt.id,
        claims: {
          "iss" => origin.origin,
          "sub" => actor.public_id,
          "authentication_epoch" => actor.authentication_epoch,
          "sid" => PublicId.generate,
          "jti" => SecureRandom.uuid,
          "auth_time" => clock.to_i,
          "exp" => (clock + 5.minutes).to_i,
          "acr" => "aal2",
          "amr" => ["passkey"],
        },
      )
      commit =
        lambda do |**arguments|
          assert_equal deadline, arguments.fetch(:attempt_expires_at)
          committer = RpCallbackCommitter.new(**arguments)
          reader = committer.method(:existing_session_for)
          delayed_read =
            lambda do |anchor|
              clock = deadline
              reader.call(anchor)
            end
          committer.stub(:existing_session_for, delayed_read) { committer.call }
        end
      receipt_model = (realm == :app) ? RpBaseAppConsumedIdTokenJti : RpBaseOrgConsumedIdTokenJti
      finalizer = BaseFapiLoginFinalizer.new(origin:, realm:, visa: VisaStatus.new(sender, true))

      attempt_model.superclass.stub(:database_now, -> { clock }) do
        RpCallbackCommitter.stub(:call, commit) do
          assert_no_difference [-> { session_model.count }, -> { receipt_model.count }] do
            assert_nil finalizer.call(exchange:, handle:, session_public_id: nil)
          end
        end
      end

      assert_equal deadline, clock
      assert_equal "expired", attempt.reload.status
    end
  end

  test "only requested withdrawal permits issuance among logout, cancellation, stale epoch and preparation" do
    origin = Oidc::AcmeServiceOrigin.from("https://visa.example.test", default_scheme: "https")
    sender = BaseFapiVisaClient.new(origin:, realm: :app).sender
    finalizer = BaseFapiLoginFinalizer.new(origin:, visa: VisaStatus.new(sender, true))
    actor = active_account(:app)
    %i(logout cancellation epoch withdrawal).each do |event|
      handle = SecureRandom.urlsafe_base64(32)
      digest = RpLoginAttempt.handle_digest!(handle)
      now = Time.current.to_i
      sid = PublicId.generate
      attempt = RpLoginAttempt.create!(
        handle_digest: digest, state_digest: Digest::SHA256.digest(event.to_s),
        client_id: "base-app-ww", issuer: origin.origin, nonce: "nonce", verifier: "v" * 43,
        sender_key_version: sender.version, dpop_jkt: sender.thumbprint, return_path: "/dashboard",
        status: "exchanging", expires_at: RpLoginAttempt.database_now + 30.minutes,
      )
      authentication_epoch = actor.reload.authentication_epoch
      case event
      when :logout
        RpBaseAppOpSessionTombstone.create!(
          issuer: origin.origin, realm: "app", client_id: "base-app-ww", sid:,
          revoked_at: RpLoginAttempt.database_now,
        )

        assert_not RpBaseAppOpSessionBinding.exists?(issuer: origin.origin, sid:)
      when :cancellation

        assert RpLoginAttempt.with_slot(digest) { attempt.transition_locked!("cancelled") }
      when :epoch
        IdentityAuthenticationStopRecorder.call(actor:, reason: "sign_risk")

        assert_predicate actor.reload, :sign_in_allowed?
        assert_operator actor.authentication_epoch, :>, authentication_epoch
      when :withdrawal
        ClientWithdrawalFlow.create!(client: actor, status_id: ClientWithdrawalFlowStatus::REQUESTED)

        assert_not_predicate actor.reload, :withdrawal_in_progress?
      end
      exchange = BaseFapiLoginExchangeOperation::Result.new(
        outcome: :verified, attempt_id: attempt.id,
        claims: {
          "iss" => origin.origin,
          "sub" => actor.public_id,
          "authentication_epoch" => authentication_epoch,
          "sid" => sid,
          "jti" => SecureRandom.uuid,
          "auth_time" => now,
          "exp" => now + 300,
          "acr" => "aal2",
          "amr" => ["passkey"],
        },
      )

      if event == :withdrawal
        assert_difference ["RpBaseAppSession.count", "RpLoginAttemptSession.count"], 1 do
          assert_predicate finalizer.call(exchange:, handle:, session_public_id: nil).session, :active?
        end
        assert_equal "completed", attempt.reload.status
      else
        assert_no_difference ["RpBaseAppSession.count", "RpLoginAttemptSession.count"] do
          assert_nil finalizer.call(exchange:, handle:, session_public_id: nil)
        end
        assert_equal "failed", attempt.reload.status if event == :epoch
      end
    end
    reasons = ClientChronicle.where(subject_id: actor.id, event_id: ClientChronicleEvent::LOGIN_FAILED).pluck(:context)

    assert_includes reasons, { "reason" => "authentication_epoch_mismatch" }
    assert_includes reasons, { "reason" => "session_refused" }
  end

  private

  def active_account(realm)
    if realm == :app
      Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    else
      Operator.create!(security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE)
    end
  end
end

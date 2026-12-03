# frozen_string_literal: true

require "test_helper"
require "timeout"

class BaseAppCallbackRevocationTest < ActiveSupport::TestCase
  VisaStatus =
    Struct.new(:sender, :expected_sid) do
      def session_valid_for(sid:) = (300 if sid == expected_sid)
    end

  self.use_transactional_tests = false
  self.fixture_table_names = []

  test "a callback waiting on an uncommitted revocation reads the new epoch before creating a session" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    origin = Oidc::AcmeServiceOrigin.from("https://visa.example.test", default_scheme: "https")
    sender = BaseFapiVisaClient.new(origin:, realm: :app).sender
    handle = SecureRandom.urlsafe_base64(32)
    attempt = RpLoginAttempt.create!(
      client_id: RpLoginAttempt::CLIENT_ID, issuer: origin.origin,
      handle_digest: RpLoginAttempt.handle_digest!(handle), state_digest: Digest::SHA256.digest(SecureRandom.uuid),
      nonce: SecureRandom.uuid, verifier: "v" * 43, sender_key_version: sender.version, dpop_jkt: sender.thumbprint,
      return_path: "/dashboard", status: "exchanging", expires_at: RpLoginAttempt.database_now + 30.minutes,
    )
    sid = PublicId.generate
    now = Time.current.to_i
    exchange = BaseFapiLoginExchangeOperation::Result.new(
      outcome: :verified, attempt_id: attempt.id,
      claims: {
        "iss" => origin.origin,
        "sub" => actor.public_id,
        "authentication_epoch" => actor.authentication_epoch,
        "sid" => sid,
        "jti" => SecureRandom.uuid,
        "auth_time" => now,
        "exp" => now + 300,
        "acr" => "aal2",
        "amr" => ["passkey"],
      },
    )
    visa = VisaStatus.new(sender, sid)
    ready = Queue.new
    worker = nil
    Client.transaction do
      IdentityAuthenticationStopRecorder.call(actor:, reason: "sign_risk")
      worker =
        Thread.new do
          Client.transaction do
            ready << Client.lease_connection.select_value("SELECT pg_backend_pid()")
            BaseFapiLoginFinalizer.new(origin:, visa:).call(exchange:, handle:, session_public_id: nil)
          end
        ensure
          ActiveRecord::Base.connection_handler.clear_active_connections!
        end
      Timeout.timeout(10) do
        pid = Integer(ready.pop)
        Client.uncached do
          until Client.lease_connection.select_value("SELECT pg_backend_pid() = ANY(pg_blocking_pids(#{pid}))")
            flunk("callback returned before revocation committed") unless worker.alive?

            Thread.pass
          end
        end
      end
    end

    assert_nil Timeout.timeout(10) { worker.value }
    assert_equal "failed", attempt.reload.status
    assert_not RpLoginAttemptSession.exists?(rp_login_attempt_id: attempt.id)
    assert_not RpBaseAppOpSessionBinding.exists?(issuer: origin.origin, sid:)
    assert ClientChronicle.exists?(
      subject_id: actor.id, event_id: ClientChronicleEvent::LOGIN_FAILED,
      context: { reason: "authentication_epoch_mismatch" },
    )
  ensure
    worker&.join(10)
    attempt&.delete
    if actor
      ClientChronicle.where(subject_id: actor.id).delete_all
      AppIdentityAuthenticationEvent.where(actor_ref: actor.id.to_s).delete_all
      actor.delete
    end
  end
end

# frozen_string_literal: true

require "test_helper"

class BaseAppTotpRemovalTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  setup do
    @client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    cell = RpCellBinding.fetch("rp_base_app")
    issuer = rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id))
    @now = RpBaseAppRecord.database_now.change(usec: 0)
    @session = seed_rp_cell_session(
      cell:, issuer:, subject: @client.public_id, sid: SecureRandom.uuid, absolute_expires_at: @now + 1.hour,
    )
    @anchor = RpBaseAppOpSessionBinding.find(@session.op_session_binding_id)
  end

  teardown do
    if @session
      RpBaseAppSessionStepUpEvidence.where(rp_session_id: @session.id).delete_all
      RpStepUpState.where(rp_session_id: @session.id).delete_all
      RpBaseAppSessionAuthenticationEvidence.where(rp_session_id: @session.id).delete_all
      RpBaseAppSession.where(id: @session.id).delete_all
      binding = RpBaseAppOpSessionBinding.find_by(id: @session.op_session_binding_id)
      if binding
        identity_id = binding.identity_binding_id
        binding.delete
        identity = RpBaseAppIdentityBinding.find_by(id: identity_id)
        if identity
          principal_id = identity.principal_id
          identity.delete
          RpBaseAppPrincipal.where(id: principal_id).delete_all
        end
      end
    end
    if @client
      ClientTotpCredential.where(user_id: @client.id).delete_all
      ClientPasskey.where(user_id: @client.id).delete_all
      ClientEmail.where(user_id: @client.id).delete_all
      Client.where(id: @client.id).delete_all
    end
  end

  test "removal accepts evidence at auth_time plus 299 seconds and refuses it at 300" do
    totp = install_totp
    install_passkey

    [299, 300].each do |age|
      frozen = RpBaseAppRecord.database_now.change(usec: 0)
      evidence = nil
      result = nil
      RpBaseAppRecord.stub(:database_now, frozen) do
        evidence = install_evidence(age:, now: frozen)
        result = BaseAppTotpRemoval.call(actor: @client, session: @session, evidence:, public_id: totp.public_id)
      end

      if age == 299
        assert_equal :removed, result
        assert_equal ClientTotpCredentialStatus::DELETED, totp.reload.user_identity_totp_credential_status_id
        totp.update!(user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE)
      else
        assert_equal :verification_required, result
        assert_equal ClientTotpCredentialStatus::ACTIVE, totp.reload.user_identity_totp_credential_status_id
      end
    end
  end

  test "the last TOTP stays when no other usable step-up method remains" do
    totp = install_totp
    evidence = install_evidence(age: 0)

    assert_equal :blocked, BaseAppTotpRemoval.call(
      actor: @client, session: @session, evidence:, public_id: totp.public_id,
    )
    assert_equal ClientTotpCredentialStatus::ACTIVE, totp.reload.user_identity_totp_credential_status_id

    ClientEmail.create!(
      user: @client, address: "keep-#{SecureRandom.hex(4)}@example.test",
      user_email_status_id: ClientEmailStatus::VERIFIED, binding_finalized_at: Client.database_now,
    )

    assert_equal :removed, BaseAppTotpRemoval.call(
      actor: @client, session: @session, evidence:, public_id: totp.public_id,
    )
  end

  test "advanced mode does not treat a verified email as a remaining step-up method" do
    @client.update!(security_mode_id: SecurityModeConfigurable::ADVANCED)
    totp = install_totp
    ClientEmail.create!(
      user: @client, address: "advanced-#{SecureRandom.hex(4)}@example.test",
      user_email_status_id: ClientEmailStatus::VERIFIED, binding_finalized_at: Client.database_now,
    )
    evidence = install_evidence(age: 0, amr: ["passkey"])

    assert_equal :blocked, BaseAppTotpRemoval.call(
      actor: @client, session: @session, evidence:, public_id: totp.public_id,
    )
  end

  test "another client's credential and a revoked credential are not removed" do
    other = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    foreign = install_totp(owner: other)
    revoked = install_totp
    revoked.update!(user_identity_totp_credential_status_id: ClientTotpCredentialStatus::REVOKED)
    evidence = install_evidence(age: 0)

    assert_raises(ActiveRecord::RecordNotFound) do
      BaseAppTotpRemoval.call(actor: @client, session: @session, evidence:, public_id: foreign.public_id)
    end
    ClientTotpCredential.where(user_id: other.id).delete_all
    other.delete
    assert_raises(ActiveRecord::RecordNotFound) do
      BaseAppTotpRemoval.call(actor: @client, session: @session, evidence:, public_id: revoked.public_id)
    end
  end

  test "removing one of the last two TOTPs blocks the second under the client lock" do
    first = install_totp
    second = install_totp
    evidence = install_evidence(age: 0)

    assert_equal :removed, BaseAppTotpRemoval.call(
      actor: @client, session: @session, evidence:, public_id: first.public_id,
    )
    assert_equal :blocked, BaseAppTotpRemoval.call(
      actor: @client, session: @session, evidence:, public_id: second.public_id,
    )
    assert_equal 1, ClientTotpCredential.slot_consuming.where(user_id: @client.id).count
  end

  private

  def install_totp(owner: @client)
    ClientTotpCredential.create_for_user!(
      user: owner, private_key: ROTP::Base32.random_base32,
      user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
    )
  end

  def install_passkey
    @client.client_passkeys.create!(
      webauthn_id: SecureRandom.uuid, public_key: "totp-removal-fallback", uv_verified_at: @now,
    )
  end

  def install_evidence(age:, amr: ["totp"], now: @now)
    RpBaseAppSessionStepUpEvidence.where(rp_session: @session).delete_all
    state = RpStepUpState.create!(
      public_id: PublicId.generate, rp_session: @session,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:totp-removal", issuer: @anchor.issuer, realm: "APP",
      client_id: @anchor.client_id, return_target: "/identity/totps", initiating_generation: 0,
      state_id: RpStepUpStateStatus::PENDING, expires_at: @now + 10.minutes,
    )
    row = RpBaseAppSessionStepUpEvidence.create!(
      rp_session: @session, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr:, auth_time: now.to_i - age, id_token_jti_digest: SecureRandom.hex(32),
    )
    StepUpEvidenceValue.new(
      acr: row.acr, amr: row.amr, auth_time: row.auth_time, sid: @anchor.sid, sub: @client.public_id,
      client_id: @anchor.client_id, aud: [OidcClientRegistry.find!(@anchor.client_id).aud],
      jti: row.id_token_jti_digest,
    )
  end
end

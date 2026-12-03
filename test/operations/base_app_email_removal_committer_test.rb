# frozen_string_literal: true

require "test_helper"

class BaseAppEmailRemovalCommitterTest < ActiveSupport::TestCase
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
      ClientContactAuditOutbox.where(owner_ref: @client.public_id).delete_all
      ClientTelephone.where(user_id: @client.id).delete_all
      passkey_ids = ClientPasskey.where(user_id: @client.id).select(:id)
      ClientPasskeyCredentialRecord.where(client_passkey_id: passkey_ids).delete_all
      ClientTotpCredential.where(user_id: @client.id).delete_all
      ClientPasskey.where(user_id: @client.id).delete_all
      ClientEmail.where(user_id: @client.id).delete_all
      Client.where(id: @client.id).delete_all
    end
  end

  test "removal releases the email, records one released event and keeps the row as history" do
    email = install_email
    install_other_sign_in
    evidence = install_evidence(age: 0)

    assert_equal :removed, remove(email, evidence:)

    email.reload

    assert_predicate email, :binding_released?
    assert_not @client.client_emails.effective_binding.exists?
    events = ClientContactAuditOutbox.where(owner_ref: @client.public_id, contact_ref: email.public_id)

    assert_equal [%w(email released)], events.pluck(:contact_kind, :event_name)

    assert_raises(ActiveRecord::RecordNotFound) { remove(email, evidence:) }
    assert_equal 1, events.count
  end

  test "the only way to sign in is kept in NORMAL" do
    email = install_email
    install_passkey
    evidence = install_evidence(age: 0)

    assert_equal :blocked, remove(email, evidence:)
    assert_predicate email.reload, :binding_effective?
    assert_not ClientContactAuditOutbox.exists?(owner_ref: @client.public_id)
  end

  test "a protected email is refused before the guard and stays effective" do
    email = install_email
    email.update_columns(undeletable: true)
    install_other_sign_in
    evidence = install_evidence(age: 0)

    assert_equal :blocked, remove(email, evidence:)
    assert_predicate email.reload, :binding_effective?
  end

  test "removal accepts evidence at auth_time plus 299 seconds and refuses it at 300" do
    email = install_email
    install_other_sign_in

    [300, 299].each do |age|
      frozen = RpBaseAppRecord.database_now.change(usec: 0)
      result = nil
      RpBaseAppRecord.stub(:database_now, frozen) do
        result = remove(email, evidence: install_evidence(age:, now: frozen))
      end

      if age == 300
        assert_equal :verification_required, result
        assert_predicate email.reload, :binding_effective?
      else
        assert_equal :removed, result
      end
    end
  end

  test "a revoked RP session cannot remove the email" do
    email = install_email
    install_other_sign_in
    evidence = install_evidence(age: 0)
    @session.update_columns(revoked_at: RpBaseAppRecord.database_now)

    assert_equal :verification_required, remove(email, evidence:)
    assert_predicate email.reload, :binding_effective?
  end

  test "another client's email and a released email are not found" do
    other = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    foreign = install_email(owner: other)
    evidence = install_evidence(age: 0)

    assert_raises(ActiveRecord::RecordNotFound) { remove(foreign, evidence:) }
    assert_predicate foreign.reload, :binding_effective?
  ensure
    ClientEmail.where(user_id: other.id).delete_all if other
    other&.delete
  end

  private

  def remove(email, evidence:)
    BaseAppEmailRemovalCommitter.call(actor: @client, session: @session, evidence:, public_id: email.public_id)
  end

  def install_email(owner: @client)
    ClientEmail.create!(
      user: owner, address: "email-removal-#{SecureRandom.hex(4)}@example.test",
      user_email_status_id: ClientEmailStatus::VERIFIED, binding_finalized_at: Client.database_now,
    )
  end

  def install_passkey
    @client.client_passkeys.create!(
      webauthn_id: SecureRandom.uuid, public_key: "email-removal-fallback", uv_verified_at: @now,
    )
  end

  # A verified telephone and a passkey Access can use keep sign-in and step-up after the email goes.
  def install_other_sign_in
    passkey = install_passkey
    ClientPasskeyCredentialRecord.create!(
      client_passkey: passkey, credential_record_jwt: "signed-fixture",
      credential_record_digest: SecureRandom.hex(32), version: 1, created_at: Client.database_now,
    )
    @client.client_telephones.create!(
      number: "+8190#{rand(10**8).to_s.rjust(8, "0")}", user_identity_telephone_status_id: ClientTelephoneStatus::VERIFIED,
      binding_finalized_at: Client.database_now,
    )
  end

  def install_evidence(age:, amr: ["passkey"], now: @now)
    RpBaseAppSessionStepUpEvidence.where(rp_session: @session).delete_all
    state = RpStepUpState.create!(
      public_id: PublicId.generate, rp_session: @session,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:email-removal", issuer: @anchor.issuer, realm: "APP",
      client_id: @anchor.client_id, return_target: "/identity/emails", initiating_generation: 0,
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

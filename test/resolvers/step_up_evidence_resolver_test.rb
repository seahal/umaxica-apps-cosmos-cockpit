# frozen_string_literal: true

require "test_helper"

class StepUpEvidenceResolverTest < ActiveSupport::TestCase
  self.fixture_table_names = []

  setup do
    @actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    @cell = RpCellBinding.fetch("rp_base_app")
    @issuer = rp_test_issuer_for(OidcClientRegistry.find!(@cell.client_id))
    @subject = @actor.public_id
    @sid = SecureRandom.alphanumeric(21)
    @now = RpBaseAppRecord.database_now
    @rp_session = seed_rp_cell_session(
      cell: @cell,
      issuer: @issuer,
      subject: @subject,
      sid: @sid,
      absolute_expires_at: @now + 1.hour,
    )
    binding = RpBaseAppOpSessionBinding.includes(identity_binding: :principal).find(@rp_session.op_session_binding_id)
    @principal = binding.identity_binding.principal
    @payload = {
      "iss" => @issuer,
      "aud" => [OidcClientRegistry.find!(@cell.client_id).aud],
      "sid" => @sid,
      "sub" => @subject,
      "client_id" => @cell.client_id,
      AuthenticationContextValue::CLAIM => AuthenticationContextValue::NORMAL_KEY,
      "acr" => StepUpEvidenceResolver::STEP_UP_ACR,
      "amr" => ["passkey"],
      "auth_time" => @now.to_i - 1,
      "exp" => @now.to_i + 60,
      "jti" => SecureRandom.hex(16),
    }
    @access_state = BrowserRpAuthentication::AccessState.new(
      status: :valid,
      resource: @principal,
      rp_session: @rp_session,
      payload: @payload,
      security_context: nil,
    )
  end

  test "only installed step-up evidence satisfies the five-minute window" do
    state = create_pending_step_up

    RpBaseAppRecord.stub(:database_now, @now) do
      assert_nil StepUpEvidenceResolver.call(access_state: @access_state, actor: @actor, cell: @cell)

      row = RpBaseAppSessionStepUpEvidence.create!(
        rp_session: @rp_session, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
        amr: ["passkey"], auth_time: @now.to_i, id_token_jti_digest: SecureRandom.hex(32),
      )
      { -1 => false, 0 => true, 299 => true, 300 => false, 301 => false }.each do |age, accepted|
        row.update!(auth_time: @now.to_i - age)
        evidence = StepUpEvidenceResolver.call(access_state: @access_state, actor: @actor, cell: @cell)

        if accepted
          assert_instance_of StepUpEvidenceValue, evidence
          assert_equal @sid, evidence.sid
          assert_equal @subject, evidence.sub
          assert_equal row.id_token_jti_digest, evidence.jti
          assert StepUpEvidenceVerifier.call(evidence:, actor: @actor, token: @rp_session)
          assert_not StepUpEvidenceVerifier.call(
            evidence: evidence.with(jti: SecureRandom.hex(32)), actor: @actor, token: @rp_session,
          )
        else
          assert_nil evidence, "expected age #{age} to be refused"
        end
      end
    end
  end

  test "App step-up evidence must use a method permitted by the current security mode" do
    state = create_pending_step_up
    RpBaseAppSessionStepUpEvidence.create!(
      rp_session: @rp_session, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["totp"], auth_time: @now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )

    RpBaseAppRecord.stub(:database_now, @now) do
      @actor.security_mode_id = SecurityModeConfigurable::NORMAL
      evidence = StepUpEvidenceResolver.call(access_state: @access_state, actor: @actor, cell: @cell)

      assert_instance_of StepUpEvidenceValue, evidence
      assert StepUpEvidenceVerifier.call(evidence:, actor: @actor, token: @rp_session)

      @actor.security_mode_id = SecurityModeConfigurable::ADVANCED

      assert_nil StepUpEvidenceResolver.call(access_state: @access_state, actor: @actor, cell: @cell)
      assert_not StepUpEvidenceVerifier.call(evidence:, actor: @actor, token: @rp_session)
    end
  end

  test "App passkey removal refuses a caller-owned principal transaction" do
    AppZenithRecord.transaction do
      assert_raises(BaseAppPasskeyRemoval::TransactionConflict) do
        BaseAppPasskeyRemoval.call(
          actor: @actor, session: @rp_session, evidence: nil,
          public_id: SecureRandom.alphanumeric(21),
        )
      end
    end
  end

  test "App social unlink refuses caller-owned transactions before locking credentials" do
    assert_raises(BaseAppSocialUnlinkOperation::TransactionConflict) do
      BaseAppSocialUnlinkOperation.call(actor: @actor, session: @rp_session, evidence: nil, provider: "google")
    end
  end

  test "passkey enrollment expires at its deadline and records permitted transitions" do
    enrollment = RpPasskeyEnrollment.create!(
      rp_session: @rp_session, public_id: PublicId.generate, client_ref: @actor.public_id,
      attempt_digest: SecureRandom.hex(32), browser_digest: SecureRandom.hex(32),
      status: "issued", expires_at: @now + RpPasskeyEnrollment::LIFETIME,
    )

    assert RpPasskeyEnrollment.unfinished_at(enrollment.expires_at - 1.second).exists?(enrollment.id)
    assert_not RpPasskeyEnrollment.unfinished_at(enrollment.expires_at).exists?(enrollment.id)

    enrollment.transition!(to: "admitted", reason: "proof_service_admitted")

    assert_equal "admitted", enrollment.reload.status
    assert_equal ["issued", "admitted"], enrollment.transitions.sole.attributes.values_at("from_status", "to_status")
    assert_raises(ArgumentError) { enrollment.transition!(to: "completed", reason: "skipped_candidate") }
  end

  test "passkey enrollment reserves the last slot only with current App step-up" do
    state = create_pending_step_up
    RpBaseAppSessionStepUpEvidence.create!(
      rp_session: @rp_session, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["passkey"], auth_time: @now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
    (9 - @actor.client_passkeys.count).times do
      @actor.client_passkeys.create!(webauthn_id: SecureRandom.uuid, public_key: "existing enrollment fixture")
    end
    browser_binding = SecureRandom.urlsafe_base64(32)
    context = { actor: @actor, session: @rp_session, browser_binding: }
    evidence = StepUpEvidenceResolver.call(access_state: @access_state, actor: @actor, cell: @cell)

    refused = RpPasskeyEnrollmentIssuer.call(**context, evidence: nil)

    assert_equal :verification_required, refused.status

    issued = RpPasskeyEnrollmentIssuer.call(**context, evidence:)

    assert_equal :issued, issued.status
    assert_equal Digest::SHA256.hexdigest(issued.reference),
                 RpPasskeyEnrollment.find_by!(rp_session: @rp_session).attempt_digest

    overflow = RpPasskeyEnrollmentIssuer.call(**context, evidence:)

    assert_equal :capacity_reached, overflow.status

    ceremony_digest = SecureRandom.hex(32)
    admitted = RpPasskeyEnrollmentAdmitter.call(reference: issued.reference, ceremony_digest:)

    assert_equal @actor.public_id, admitted.client_ref
    assert_equal @actor.webauthn_user_handle, admitted.user_handle
    assert_equal @actor.client_passkeys.order(:id).pluck(:webauthn_id), admitted.excluded_credentials
    assert_nil RpPasskeyEnrollmentAdmitter.call(reference: issued.reference, ceremony_digest:)
  end

  test "passkey enrollment candidate replay returns the same reference and rejects a different candidate" do
    reference = SecureRandom.urlsafe_base64(32)
    ceremony_digest = SecureRandom.hex(32)
    enrollment = RpPasskeyEnrollment.create!(
      rp_session: @rp_session, public_id: PublicId.generate, client_ref: @actor.public_id,
      attempt_digest: Digest::SHA256.hexdigest(reference), browser_digest: SecureRandom.hex(32),
      status: "admitted", expires_at: @now + RpPasskeyEnrollment::LIFETIME,
    )
    RpPasskeyEnrollmentAdmission.create!(enrollment:, ceremony_digest:)
    credential = {
      "cid" => "credential",
      "cpk" => "public-key",
      "uh" => @actor.webauthn_user_handle,
      "be" => true,
      "bs" => false,
      "cnt" => 0,
      "uv" => true,
      "crd" => "signed fixture",
    }
    checked = ClientAuthCredentialRecordVerifier::Result.new(
      status: :verified, reason: nil, claims: {
        "sub" => @actor.public_id,
        "credential_id" => "credential",
        "public_key" => "public-key",
        "user_handle" => @actor.webauthn_user_handle,
        "backup_eligible" => true,
        "sign_count" => 0,
      },
    )
    context = { reference:, client_ref: @actor.public_id, ceremony_digest: }
    ClientAuthCredentialRecordVerifier.stub(:new, ->(**) { Struct.new(:call).new(checked) }) do
      received = RpPasskeyEnrollmentCandidateReceiver.call(**context, credential:)
      retried = RpPasskeyEnrollmentCandidateReceiver.call(**context, credential:)

      assert_equal received.reference, retried.reference
      assert_nil RpPasskeyEnrollmentCandidateReceiver.call(**context, credential: credential.merge("bs" => true))
      assert_equal "candidate_received", enrollment.reload.status
      assert_equal 1, enrollment.transitions.count
    end
  end

  test "an OP cancellation is accepted once for the initiating browser" do
    raw_state = SecureRandom.urlsafe_base64(32)
    browser_nonce = SecureRandom.urlsafe_base64(32)
    browser_digest = Digest::SHA256.hexdigest(["op-mediated-step-up", @cell.client_id, browser_nonce].join("\0"))
    state = create_pending_step_up(raw_state:, browser_digest:)
    callback = {
      cell: @cell,
      rp_session: @rp_session,
      state: raw_state,
      issuer: @issuer,
      actor: @actor,
      code: nil,
      error: "access_denied",
    }

    assert_nil RpStepUpCallback.call(**callback, browser_nonce: SecureRandom.urlsafe_base64(32))
    assert_equal RpStepUpStateStatus::PENDING, state.reload.state_id
    assert_equal "/settings/security", RpStepUpCallback.call(**callback, browser_nonce:)
    assert_equal RpStepUpStateStatus::CANCELLED, state.reload.state_id
    assert_nil RpStepUpCallback.call(**callback, browser_nonce:)
    assert_not RpBaseAppSessionStepUpEvidence.exists?(rp_session: @rp_session)
  end

  test "rejects step-up evidence when its authenticated OP issuer differs from the stored binding" do
    wrong_issuer = @access_state.with(payload: @payload.merge("iss" => "https://wrong-issuer.example.test"))

    RpBaseAppRecord.stub(:database_now, @now) do
      assert_nil StepUpEvidenceResolver.call(access_state: wrong_issuer, actor: @actor, cell: @cell)
    end
  end

  test "rejects a local event for another grant, subject, audience, or malformed method attribution" do
    wrong_sid = @access_state.with(payload: @payload.merge("sid" => SecureRandom.alphanumeric(21)))
    wrong_subject = @access_state.with(payload: @payload.merge("sub" => "another-subject"))
    wrong_audience = @access_state.with(payload: @payload.merge("aud" => ["another-client"]))
    malformed_amr = @access_state.with(payload: @payload.merge("amr" => "passkey"))

    RpBaseAppRecord.stub(:database_now, @now) do
      assert_nil StepUpEvidenceResolver.call(access_state: wrong_sid, actor: @actor, cell: @cell)
      assert_nil StepUpEvidenceResolver.call(access_state: wrong_subject, actor: @actor, cell: @cell)
      assert_nil StepUpEvidenceResolver.call(access_state: wrong_audience, actor: @actor, cell: @cell)
      assert_nil StepUpEvidenceResolver.call(access_state: malformed_amr, actor: @actor, cell: @cell)
    end
  end

  test "current App Step-Up evidence cannot authorize a standby authentication context" do
    RpBaseAppSessionStepUpEvidence.create!(
      rp_session: @rp_session, rp_step_up_state: create_pending_step_up, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["passkey"], auth_time: @now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
    standby = @access_state.with(
      payload: @payload.merge(AuthenticationContextValue::CLAIM => AuthenticationContextValue::STANDBY_KEY),
    )

    assert_instance_of StepUpEvidenceValue,
                       StepUpEvidenceResolver.call(access_state: @access_state, actor: @actor, cell: @cell)
    assert_nil StepUpEvidenceResolver.call(access_state: standby, actor: @actor, cell: @cell)
  end

  test "rejects step-up evidence in an ORG standby authentication context" do
    actor = Operator.create!(security_mode_id: SecurityModeConfigurable::ADVANCED)
    cell = RpCellBinding.fetch("rp_base_org")
    issuer = rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id))
    subject = actor.public_id
    sid = SecureRandom.alphanumeric(21)
    now = RpBaseOrgRecord.database_now
    session = seed_rp_cell_session(
      cell:, issuer:, subject:, sid:, absolute_expires_at: now + 1.hour,
    )
    binding = RpBaseOrgOpSessionBinding.includes(identity_binding: :principal).find(session.op_session_binding_id)
    client = OidcClientRegistry.find!(cell.client_id)
    access_state = BrowserRpAuthentication::AccessState.new(
      status: :valid,
      resource: binding.identity_binding.principal,
      rp_session: session,
      payload: {
        "iss" => issuer,
        "aud" => [client.aud],
        "sid" => sid,
        "sub" => subject,
        "client_id" => cell.client_id,
        AuthenticationContextValue::CLAIM => AuthenticationContextValue::STANDBY_KEY,
        "acr" => StepUpEvidenceResolver::STEP_UP_ACR,
        "amr" => ["passkey"],
        "auth_time" => now.to_i - 1,
        "exp" => now.to_i + 60,
        "jti" => SecureRandom.hex(16),
      },
      security_context: nil,
    )

    RpBaseOrgRecord.stub(:database_now, now) do
      assert_nil StepUpEvidenceResolver.call(access_state:, actor:, cell:)
    end
  end

  private

  def create_pending_step_up(raw_state: SecureRandom.urlsafe_base64(32), browser_digest: SecureRandom.hex(32))
    RpStepUpState.create!(
      public_id: SecureRandom.alphanumeric(21), rp_session: @rp_session,
      state_digest: Digest::SHA256.hexdigest(raw_state), browser_binding_digest: browser_digest,
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:test-value",
      issuer: @issuer, realm: "APP", client_id: @cell.client_id,
      return_target: "/settings/security", initiating_generation: 0,
      state_id: RpStepUpStateStatus::PENDING, expires_at: @now + 15.minutes,
    )
  end
end

# frozen_string_literal: true

require "test_helper"
require "timeout"

class RpPasskeyEnrollmentFinalizerTest < ActiveSupport::TestCase
  self.use_transactional_tests = false
  self.fixture_table_names = []

  setup do
    @actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    cell = RpCellBinding.fetch("rp_base_app")
    issuer = rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id))
    @now = RpBaseAppRecord.database_now
    @session = seed_rp_cell_session(
      cell:, issuer:, subject: @actor.public_id, sid: SecureRandom.uuid, absolute_expires_at: @now + 1.hour,
    )
    @anchor = RpBaseAppOpSessionBinding.find(@session.op_session_binding_id)
    @identity = RpBaseAppIdentityBinding.find(@anchor.identity_binding_id)
  end

  teardown do
    Array(@lookup_jtis).each do |jti|
      ClientAuthenticationProofReceipt.where(jti_digest: Digest::SHA256.hexdigest(jti)).delete_all
    end
    RpBaseAppSessionStepUpEvidence.where(rp_session_id: @session.id).delete_all if @session
    RpStepUpState.where(id: @step_up.id).delete_all if @step_up
    if @other_session
      RpBaseAppSession.where(id: @other_session.id).delete_all
      RpBaseAppOpSessionBinding.where(id: @other_session.op_session_binding_id).delete_all
    end
    if @session
      RpBaseAppSession.where(id: @session.id).delete_all
      RpBaseAppOpSessionBinding.where(id: @anchor.id).delete_all if @anchor
      if @identity
        RpBaseAppIdentityBinding.where(id: @identity.id).delete_all
        RpBaseAppPrincipal.where(id: @identity.principal_id).delete_all
      end
    end
    if @actor
      ClientExternalIdentity.where(client_id: @actor.id).delete_all
      ClientTotpCredential.where(user_id: @actor.id).delete_all
      passkeys = ClientPasskey.where(user_id: @actor.id)
      ClientPasskeyCredentialRecord.where(client_passkey_id: passkeys.select(:id)).delete_all
      passkeys.delete_all
      ClientPasskeyAuditOutbox.where(actor_ref: @actor.public_id).delete_all
      ClientEmail.where(user_id: @actor.id).delete_all
      ClientContactAuditOutbox.where(owner_ref: @actor.public_id).delete_all
      Client.where(id: @actor.id).delete_all
    end
  end

  test "NORMAL last passkey removal commits after recent App social sign-in with usable TOTP" do
    passkey = PasskeyRegistrationOperation.call!(
      actor: @actor, passkey_class: ClientPasskey, signed_record: "removal fixture #{SecureRandom.uuid}",
      audit: { event_type: "passkey.registered.settings", surface: "app" },
      attributes: { webauthn_id: SecureRandom.uuid, public_key: "normal-removal", uv_verified_at: @now },
    )
    totp = ClientTotpCredential.create_for_user!(
      user: @actor, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
      title: "Authenticator", private_key: ROTP::Base32.random_base32,
    )
    social_identity = ClientExternalIdentity.create!(
      client: @actor, provider: "google", issuer: "https://accounts.google.com",
      subject: SecureRandom.uuid, audience: "test-google-client", verification_authority: "omniauth-google-oauth2",
      verified_at: @now, last_authenticated_at: @now,
    )
    authentication = RpBaseAppSessionAuthenticationEvidence.find_by!(rp_session: @session)
    @step_up = RpStepUpState.create!(
      public_id: PublicId.generate, rp_session: @session,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:social-removal-fixture", issuer: @anchor.issuer, realm: "APP",
      client_id: @anchor.client_id, return_target: "/identity/passkeys", initiating_generation: 0,
      state_id: RpStepUpStateStatus::PENDING, expires_at: @now + 10.minutes,
    )
    step_up = RpBaseAppSessionStepUpEvidence.create!(
      rp_session: @session, rp_step_up_state: @step_up, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["totp"], auth_time: @now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
    evidence = StepUpEvidenceValue.new(
      acr: step_up.acr, amr: step_up.amr, auth_time: step_up.auth_time,
      sid: @anchor.sid, sub: @actor.public_id, client_id: @anchor.client_id,
      aud: [OidcClientRegistry.find!(@anchor.client_id).aud], jti: step_up.id_token_jti_digest,
    )
    context = { actor: @actor, session: @session, evidence:, public_id: passkey.public_id }

    assert_equal :blocked, BaseAppPasskeyRemoval.call(**context)
    assert ClientPasskey.exists?(passkey.id)
    assert_not ClientPasskeyAuditOutbox.exists?(event_type: "passkey.removed", external_id: passkey.external_id)

    authentication.update!(amr: ["google"], auth_time: @now.to_i)

    assert_equal :removed, BaseAppPasskeyRemoval.call(**context)
    assert_not ClientPasskey.exists?(passkey.id)
    assert_not ClientPasskeyCredentialRecord.exists?(client_passkey_id: passkey.id)
    assert ClientPasskeyAuditOutbox.exists?(event_type: "passkey.removed", external_id: passkey.external_id)
    assert_predicate social_identity.reload, :active?
    assert_predicate totp.reload, :active?
    assert StepUpEvidenceVerifier.call(evidence:, actor: @actor, token: @session)
  end

  test "two independent connections reserve exactly one available App passkey slot" do
    (ClientPasskey::MAX_PASSKEYS_PER_USER - 1).times do
      @actor.client_passkeys.create!(webauthn_id: SecureRandom.uuid, public_key: "retained-capacity-fixture")
    end
    @step_up = RpStepUpState.create!(
      public_id: PublicId.generate, rp_session: @session,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:capacity-test", issuer: @anchor.issuer, realm: "APP",
      client_id: @anchor.client_id, return_target: "/identity/passkeys", initiating_generation: 0,
      state_id: RpStepUpStateStatus::PENDING, expires_at: @now + 10.minutes,
    )
    stored = RpBaseAppSessionStepUpEvidence.create!(
      rp_session: @session, rp_step_up_state: @step_up, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["passkey"], auth_time: @now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
    evidence = StepUpEvidenceValue.new(
      acr: stored.acr, amr: stored.amr, auth_time: stored.auth_time,
      sid: @anchor.sid, sub: @actor.public_id, client_id: @anchor.client_id,
      aud: [OidcClientRegistry.find!(@anchor.client_id).aud], jti: stored.id_token_jti_digest,
    )
    ready = Queue.new
    start = Queue.new
    workers =
      2.times.map do
        Thread.new do
          AppZenithRecord.connection_pool.with_connection(prevent_permanent_checkout: true) do |connection|
            actor = Client.find(@actor.id)
            session = RpBaseAppSession.find(@session.id)
            ready << connection.select_value("SELECT pg_backend_pid()")
            start.pop
            RpPasskeyEnrollmentIssuer.call(
              actor:, session:, evidence:, browser_binding: SecureRandom.urlsafe_base64(32),
            )
          end
        end
      end
    backends = Timeout.timeout(10) { Array.new(2) { ready.pop } }
    2.times { start << true }
    outcomes = Timeout.timeout(10) { workers.map(&:value) }

    assert_equal 2, backends.uniq.size
    assert_equal({ issued: 1, capacity_reached: 1 }, outcomes.map(&:status).tally)
    assert_equal 1, RpPasskeyEnrollment.unfinished_at(@now).where(client_ref: @actor.public_id).count
  ensure
    workers&.size&.times { start << true }
    workers&.each(&:join)
  end

  test "enrolled credentials can be looked up and removed without being recreated by replay" do
    browser_binding = SecureRandom.urlsafe_base64(32)
    reference = SecureRandom.hex(32)
    enrollment = RpPasskeyEnrollment.create!(
      rp_session: @session, bootstrap: false, public_id: PublicId.generate, client_ref: @actor.public_id,
      attempt_digest: SecureRandom.hex(32), browser_digest: Digest::SHA256.hexdigest(browser_binding),
      status: "candidate_received", expires_at: @now + 10.minutes,
    )
    RpPasskeyEnrollmentCandidate.create!(
      enrollment:, candidate_digest: SecureRandom.hex(32), result_digest: Digest::SHA256.hexdigest(reference),
      credential: {
        "cid" => SecureRandom.urlsafe_base64(32),
        "cpk" => Base64.urlsafe_encode64("public key"),
        "cnt" => 0,
        "be" => false,
        "bs" => false,
        "crd" => "signed fixture",
      },
    )
    context = { actor: @actor, session: @session, reference: }
    @other_session = seed_rp_cell_session(
      cell: RpBaseAppSession::CELL, issuer: @anchor.issuer, subject: @actor.public_id,
      sid: SecureRandom.uuid, absolute_expires_at: @now + 1.hour,
    )

    assert_no_difference ["ClientPasskey.count", "ClientPasskeyAuditOutbox.count"] do
      assert_equal :refused, RpPasskeyEnrollmentFinalizer.call(
        actor: @actor, session: @other_session, reference:, browser_binding:,
      )
    end

    assert_equal :refused,
                 RpPasskeyEnrollmentFinalizer.call(**context, browser_binding: SecureRandom.urlsafe_base64(32))
    assert_equal :completed, RpPasskeyEnrollmentFinalizer.call(**context, browser_binding:)
    assert_equal "completed", enrollment.reload.status

    enrollment.update!(expires_at: @now - 1.second)

    assert_equal :completed, RpPasskeyEnrollmentFinalizer.call(**context, browser_binding:)
    assert_equal 1, @actor.client_passkeys.count
    @lookup_jtis = Array.new(2) { SecureRandom.uuid }
    lookup = ClientAuthenticationProofCommitter.call!(
      claims: {
        "operation" => "credential_lookup",
        "credential_id" => @actor.client_passkeys.sole.webauthn_id,
        "jti" => @lookup_jtis.first,
        "exp" => Client.database_now.to_i + 60,
      },
    )

    assert_equal "credential", lookup.status
    assert_equal @actor.public_id, lookup.client_public_id
    assert_equal "signed fixture", lookup.credential_record
    assert_equal 1, ClientPasskeyAuditOutbox.where(operation_ref: enrollment.public_id).count

    passkey = @actor.client_passkeys.sole
    2.times do
      PasskeyRegistrationOperation.call!(
        actor: @actor, passkey_class: ClientPasskey, signed_record: "replacement fixture #{SecureRandom.uuid}",
        audit: { event_type: "passkey.registered.settings", surface: "app" },
        attributes: { webauthn_id: SecureRandom.urlsafe_base64(32), public_key: "replacement", uv_verified_at: @now },
      )
    end
    @actor.update!(security_mode_id: SecurityModeConfigurable::ADVANCED)
    @step_up = RpStepUpState.create!(
      public_id: PublicId.generate, rp_session: @session,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:removal-test", issuer: @anchor.issuer, realm: "APP",
      client_id: @anchor.client_id, return_target: "/identity/passkeys", initiating_generation: 0,
      state_id: RpStepUpStateStatus::PENDING, expires_at: @now + 10.minutes,
    )
    stored = RpBaseAppSessionStepUpEvidence.create!(
      rp_session: @session, rp_step_up_state: @step_up, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["passkey"], auth_time: @now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
    evidence = StepUpEvidenceValue.new(
      acr: stored.acr, amr: stored.amr, auth_time: stored.auth_time,
      sid: @anchor.sid, sub: @actor.public_id, client_id: @anchor.client_id,
      aud: [OidcClientRegistry.find!(@anchor.client_id).aud], jti: stored.id_token_jti_digest,
    )

    assert_equal :removed, BaseAppPasskeyRemoval.call(
      actor: @actor, session: @session, evidence:, public_id: passkey.public_id,
    )
    assert_not ClientPasskeyCredentialRecord.exists?(client_passkey_id: passkey.id)
    assert_equal 2, @actor.client_passkeys.count
    assert ClientPasskeyAuditOutbox.exists?(event_type: "passkey.removed", external_id: passkey.external_id)
    assert StepUpEvidenceVerifier.call(evidence:, actor: @actor, token: @session)

    lookup_after_removal = ClientAuthenticationProofCommitter.call!(
      claims: {
        "operation" => "credential_lookup",
        "credential_id" => passkey.webauthn_id,
        "jti" => @lookup_jtis.last,
        "exp" => Client.database_now.to_i + 60,
      },
    )

    assert_equal "not_active", lookup_after_removal.status
    assert_equal :completed, RpPasskeyEnrollmentFinalizer.call(**context, browser_binding:)
    assert_equal 2, @actor.client_passkeys.count
  end

  test "completion waiting on an RP binding refuses after that binding is revoked" do
    browser_binding = SecureRandom.urlsafe_base64(32)
    reference = SecureRandom.hex(32)
    enrollment = RpPasskeyEnrollment.create!(
      rp_session: @session, bootstrap: false, public_id: PublicId.generate, client_ref: @actor.public_id,
      attempt_digest: SecureRandom.hex(32), browser_digest: Digest::SHA256.hexdigest(browser_binding),
      status: "candidate_received", expires_at: @now + 10.minutes,
    )
    RpPasskeyEnrollmentCandidate.create!(
      enrollment:, candidate_digest: SecureRandom.hex(32), result_digest: Digest::SHA256.hexdigest(reference),
      credential: {
        "cid" => SecureRandom.urlsafe_base64(32),
        "cpk" => Base64.urlsafe_encode64("revocation-key"),
        "cnt" => 0,
        "be" => false,
        "bs" => false,
        "crd" => "revocation fixture #{SecureRandom.uuid}",
      },
    )
    started = Queue.new
    worker = nil
    assert_no_difference ["ClientPasskey.count", "ClientPasskeyAuditOutbox.count"] do
      @anchor.with_lock do
        worker =
          Thread.new do
            RpBaseAppRecord.connection_pool.with_connection(prevent_permanent_checkout: true) do |connection|
              actor = Client.find(@actor.id)
              session = RpBaseAppSession.find(@session.id)
              started << connection.select_value("SELECT pg_backend_pid()")
              RpPasskeyEnrollmentFinalizer.call(actor:, session:, reference:, browser_binding:)
            end
          end
        Timeout.timeout(10) do
          pid = Integer(started.pop)
          connection = RpBaseAppRecord.lease_connection
          RpBaseAppRecord.uncached do
            sleep 0.01 until connection.select_value("SELECT cardinality(pg_blocking_pids(#{pid})) > 0")
          end
        end
        @anchor.revoke!
      end
      outcome = Timeout.timeout(10) { worker.value }

      assert_equal :refused, outcome
    end
    assert_equal "candidate_received", enrollment.reload.status
  ensure
    worker&.join
  end

  test "a principal receipt recovers an expired candidate whose RP completion did not commit" do
    browser_binding = SecureRandom.urlsafe_base64(32)
    reference = SecureRandom.hex(32)
    credential_id = SecureRandom.urlsafe_base64(32)
    enrollment = RpPasskeyEnrollment.create!(
      rp_session: @session, bootstrap: false, public_id: PublicId.generate, client_ref: @actor.public_id,
      attempt_digest: SecureRandom.hex(32), browser_digest: Digest::SHA256.hexdigest(browser_binding),
      status: "candidate_received", expires_at: @now - 1.second,
    )
    RpPasskeyEnrollmentCandidate.create!(
      enrollment:, candidate_digest: SecureRandom.hex(32), result_digest: Digest::SHA256.hexdigest(reference),
      credential: { "cid" => credential_id },
    )
    context = { actor: @actor, session: @session, reference: }

    assert_equal :refused, RpPasskeyEnrollmentFinalizer.call(**context, browser_binding:)

    registered = PasskeyRegistrationOperation.call!(
      actor: @actor, passkey_class: ClientPasskey, signed_record: "recovery fixture #{SecureRandom.uuid}",
      attributes: { webauthn_id: credential_id, public_key: "recovery-key", uv_verified_at: @now },
      audit: { event_type: "passkey.registered.settings", surface: "app", operation_ref: enrollment.public_id },
    )
    assert_no_difference ["ClientPasskey.count", "ClientPasskeyAuditOutbox.count"] do
      other_browser_binding = SecureRandom.urlsafe_base64(32)

      assert_equal :refused, RpPasskeyEnrollmentFinalizer.call(**context, browser_binding: other_browser_binding)
      assert_equal "candidate_received", enrollment.reload.status
      assert_equal :completed, RpPasskeyEnrollmentFinalizer.call(**context, browser_binding:)
    end

    assert_equal "completed", enrollment.reload.status
    assert_equal registered.id, @actor.client_passkeys.sole.id
  end

  test "a pending bootstrap passkey cannot commit after another first method is registered" do
    browser = SecureRandom.urlsafe_base64(32)
    reference = SecureRandom.hex(32)
    enrollment = RpPasskeyEnrollment.create!(
      rp_session: @session, bootstrap: true, public_id: PublicId.generate, client_ref: @actor.public_id,
      attempt_digest: SecureRandom.hex(32), browser_digest: Digest::SHA256.hexdigest(browser),
      status: "candidate_received", expires_at: @now + 10.minutes,
    )
    RpPasskeyEnrollmentCandidate.create!(
      enrollment:, candidate_digest: SecureRandom.hex(32), result_digest: Digest::SHA256.hexdigest(reference),
      credential: { "cid" => SecureRandom.urlsafe_base64(32) },
    )
    ClientTotpCredential.create_for_user!(
      user: @actor, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
      title: "Authenticator", private_key: ROTP::Base32.random_base32,
    )

    assert_no_difference ["ClientPasskey.count", "ClientPasskeyAuditOutbox.count"] do
      assert_equal :refused,
                   RpPasskeyEnrollmentFinalizer.call(
                     actor: @actor, session: @session, reference:,
                     browser_binding: browser,
                   )
    end
    assert_equal "refused", enrollment.reload.status
  end

  test "completion refuses a candidate when another writer has filled the last slot" do
    reference = SecureRandom.hex(32)
    browser_binding = SecureRandom.urlsafe_base64(32)
    enrollment = RpPasskeyEnrollment.create!(
      rp_session: @session, bootstrap: false, public_id: PublicId.generate, client_ref: @actor.public_id,
      attempt_digest: SecureRandom.hex(32), browser_digest: Digest::SHA256.hexdigest(browser_binding),
      status: "candidate_received", expires_at: @now + 10.minutes,
    )
    RpPasskeyEnrollmentCandidate.create!(
      enrollment:, candidate_digest: SecureRandom.hex(32), result_digest: Digest::SHA256.hexdigest(reference),
      credential: { "cid" => SecureRandom.urlsafe_base64(32) },
    )
    ClientPasskey::MAX_PASSKEYS_PER_USER.times do
      @actor.client_passkeys.create!(webauthn_id: SecureRandom.uuid, public_key: "retained-capacity-fixture")
    end

    assert_no_difference ["ClientPasskey.count", "ClientPasskeyAuditOutbox.count"] do
      outcome = RpPasskeyEnrollmentFinalizer.call(actor: @actor, session: @session, reference:, browser_binding:)

      assert_equal :refused, outcome
    end
    assert_equal "refused", enrollment.reload.status
    assert_equal "principal_capacity_reached", RpPasskeyEnrollmentTransition.find_by!(enrollment:).reason
  end

  test "a second enrollment for an existing credential is refused and the original receipt remains replayable" do
    browser_binding = SecureRandom.urlsafe_base64(32)
    credential = {
      "cid" => SecureRandom.urlsafe_base64(32),
      "cpk" => Base64.urlsafe_encode64("duplicate test key"),
      "cnt" => 0,
      "be" => false,
      "bs" => false,
      "crd" => "duplicate fixture #{SecureRandom.uuid}",
    }
    references = Array.new(2) { SecureRandom.hex(32) }
    enrollments =
      references.map do |reference|
        enrollment = RpPasskeyEnrollment.create!(
          rp_session: @session, bootstrap: false, public_id: PublicId.generate, client_ref: @actor.public_id,
          attempt_digest: SecureRandom.hex(32), browser_digest: Digest::SHA256.hexdigest(browser_binding),
          status: "candidate_received", expires_at: @now + 10.minutes,
        )
        RpPasskeyEnrollmentCandidate.create!(
          enrollment:, candidate_digest: SecureRandom.hex(32), result_digest: Digest::SHA256.hexdigest(reference),
          credential:,
        )
        enrollment
      end
    context = { actor: @actor, session: @session, browser_binding: }

    assert_equal :completed, RpPasskeyEnrollmentFinalizer.call(**context, reference: references.first)
    assert_no_difference ["ClientPasskey.count", "ClientPasskeyAuditOutbox.count"] do
      assert_equal :refused, RpPasskeyEnrollmentFinalizer.call(**context, reference: references.last)
      assert_equal :completed, RpPasskeyEnrollmentFinalizer.call(**context, reference: references.first)
    end
    assert_equal "refused", enrollments.last.reload.status
    assert_equal "credential_already_registered",
                 RpPasskeyEnrollmentTransition.find_by!(enrollment: enrollments.last).reason
  end

  test "concurrent enrollment and removals preserve the ADVANCED minimum" do
    passkeys =
      Array.new(2) do
        PasskeyRegistrationOperation.call!(
          actor: @actor, passkey_class: ClientPasskey, signed_record: "initial fixture #{SecureRandom.uuid}",
          audit: { event_type: "passkey.registered.settings", surface: "app" },
          attributes: { webauthn_id: SecureRandom.uuid, public_key: "initial", uv_verified_at: @now },
        )
      end
    @actor.reload.update!(security_mode_id: SecurityModeConfigurable::ADVANCED)
    browser_binding = SecureRandom.urlsafe_base64(32)
    reference = SecureRandom.hex(32)
    enrollment = RpPasskeyEnrollment.create!(
      rp_session: @session, bootstrap: false, public_id: PublicId.generate, client_ref: @actor.public_id,
      attempt_digest: SecureRandom.hex(32), browser_digest: Digest::SHA256.hexdigest(browser_binding),
      status: "candidate_received", expires_at: @now + 10.minutes,
    )
    RpPasskeyEnrollmentCandidate.create!(
      enrollment:, candidate_digest: SecureRandom.hex(32), result_digest: Digest::SHA256.hexdigest(reference),
      credential: {
        "cid" => SecureRandom.urlsafe_base64(32),
        "cpk" => Base64.urlsafe_encode64("concurrent"),
        "cnt" => 0,
        "be" => false,
        "bs" => false,
        "crd" => "candidate fixture #{SecureRandom.uuid}",
      },
    )
    @step_up = RpStepUpState.create!(
      public_id: PublicId.generate, rp_session: @session,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:concurrent-removal", issuer: @anchor.issuer, realm: "APP",
      client_id: @anchor.client_id, return_target: "/identity/passkeys", initiating_generation: 0,
      state_id: RpStepUpStateStatus::PENDING, expires_at: @now + 10.minutes,
    )
    stored = RpBaseAppSessionStepUpEvidence.create!(
      rp_session: @session, rp_step_up_state: @step_up, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["passkey"], auth_time: @now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
    evidence = StepUpEvidenceValue.new(
      acr: stored.acr, amr: stored.amr, auth_time: stored.auth_time,
      sid: @anchor.sid, sub: @actor.public_id, client_id: @anchor.client_id,
      aud: [OidcClientRegistry.find!(@anchor.client_id).aud], jti: stored.id_token_jti_digest,
    )
    ready = Queue.new
    start = Queue.new
    AppZenithRecord.connection_pool.release_connection
    RpBaseAppRecord.connection_pool.release_connection
    workers =
      [nil, *passkeys.map(&:public_id)].map do |removal_ref|
        Thread.new do
          AppZenithRecord.connection_pool.with_connection(prevent_permanent_checkout: true) do |connection|
            actor = Client.find(@actor.id)
            session = RpBaseAppSession.find(@session.id)
            ready << connection.select_value("SELECT pg_backend_pid()")
            start.pop
            if removal_ref
              BaseAppPasskeyRemoval.call(actor:, session:, evidence:, public_id: removal_ref)
            else
              RpPasskeyEnrollmentFinalizer.call(actor:, session:, browser_binding:, reference:)
            end
          end
        end
      end
    backends = Timeout.timeout(10) { Array.new(3) { ready.pop } }
    3.times { start << true }
    registration, *removals = Timeout.timeout(10) { workers.map(&:value) }
    count_removed = removals.count(:removed)

    assert_equal 3, backends.uniq.size
    assert_equal :completed, registration
    assert_includes removals, :blocked
    assert_empty removals - %i(removed blocked)
    assert_equal 3 - count_removed, @actor.client_passkeys.count
    audits = ClientPasskeyAuditOutbox.where(actor_ref: @actor.public_id, event_type: "passkey.removed")

    assert_equal count_removed, audits.count
  ensure
    workers&.size&.times { start << true }
    workers&.each(&:join)
  end

  test "concurrent Normal-mode passkey removals preserve the last verification method" do
    passkeys =
      Array.new(2) do
        PasskeyRegistrationOperation.call!(
          actor: @actor, passkey_class: ClientPasskey, signed_record: "removal fixture #{SecureRandom.uuid}",
          audit: { event_type: "passkey.registered.settings", surface: "app" },
          attributes: { webauthn_id: SecureRandom.uuid, public_key: "normal-removal", uv_verified_at: @now },
        )
      end
    @step_up = RpStepUpState.create!(
      public_id: PublicId.generate, rp_session: @session,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:normal-removal", issuer: @anchor.issuer, realm: "APP",
      client_id: @anchor.client_id, return_target: "/identity/passkeys", initiating_generation: 0,
      state_id: RpStepUpStateStatus::PENDING, expires_at: @now + 10.minutes,
    )
    stored = RpBaseAppSessionStepUpEvidence.create!(
      rp_session: @session, rp_step_up_state: @step_up, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["passkey"], auth_time: @now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
    evidence = StepUpEvidenceValue.new(
      acr: stored.acr, amr: stored.amr, auth_time: stored.auth_time,
      sid: @anchor.sid, sub: @actor.public_id, client_id: @anchor.client_id,
      aud: [OidcClientRegistry.find!(@anchor.client_id).aud], jti: stored.id_token_jti_digest,
    )
    ready = Queue.new
    start = Queue.new
    AppZenithRecord.connection_pool.release_connection
    RpBaseAppRecord.connection_pool.release_connection
    workers =
      passkeys.map do |passkey|
        Thread.new do
          AppZenithRecord.connection_pool.with_connection(prevent_permanent_checkout: true) do |connection|
            actor = Client.find(@actor.id)
            session = RpBaseAppSession.find(@session.id)
            ready << connection.select_value("SELECT pg_backend_pid()")
            start.pop
            BaseAppPasskeyRemoval.call(actor:, session:, evidence:, public_id: passkey.public_id)
          end
        end
      end
    backends = Timeout.timeout(10) { Array.new(2) { ready.pop } }
    2.times { start << true }
    results = Timeout.timeout(10) { workers.map(&:value) }

    assert_equal 2, backends.uniq.size
    assert_equal({ removed: 1, blocked: 1 }, results.tally)
    assert_equal 1, @actor.client_passkeys.active.count
    assert_equal 1, ClientPasskeyAuditOutbox.where(actor_ref: @actor.public_id, event_type: "passkey.removed").count
  ensure
    workers&.size&.times { start << true }
    workers&.each(&:join)
  end

  test "concurrent passkey email and totp removals keep one usable Step-Up method" do
    passkey = PasskeyRegistrationOperation.call!(
      actor: @actor, passkey_class: ClientPasskey, signed_record: "cross-removal #{SecureRandom.uuid}",
      audit: { event_type: "passkey.registered.settings", surface: "app" },
      attributes: { webauthn_id: SecureRandom.uuid, public_key: "cross-removal", uv_verified_at: @now },
    )
    email = @actor.client_emails.create!(
      address: "cross-removal-#{SecureRandom.hex(4)}@example.com",
      user_email_status_id: ClientEmailStatus::VERIFIED,
    )
    email.update!(binding_finalized_at: @now)
    totp = ClientTotpCredential.create_for_user!(
      user: @actor, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
      title: "Authenticator", private_key: ROTP::Base32.random_base32,
    )
    @step_up = RpStepUpState.create!(
      public_id: PublicId.generate, rp_session: @session,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:cross-removal", issuer: @anchor.issuer, realm: "APP",
      client_id: @anchor.client_id, return_target: "/identity/passkeys", initiating_generation: 0,
      state_id: RpStepUpStateStatus::PENDING, expires_at: @now + 10.minutes,
    )
    stored = RpBaseAppSessionStepUpEvidence.create!(
      rp_session: @session, rp_step_up_state: @step_up, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["passkey"], auth_time: @now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
    evidence = StepUpEvidenceValue.new(
      acr: stored.acr, amr: stored.amr, auth_time: stored.auth_time,
      sid: @anchor.sid, sub: @actor.public_id, client_id: @anchor.client_id,
      aud: [OidcClientRegistry.find!(@anchor.client_id).aud], jti: stored.id_token_jti_digest,
    )
    calls = [
      ->(actor, session) { BaseAppPasskeyRemoval.call(actor:, session:, evidence:, public_id: passkey.public_id) },
      ->(actor, session) { BaseAppEmailRemovalCommitter.call(actor:, session:, evidence:, public_id: email.public_id) },
      ->(actor, session) { BaseAppTotpRemoval.call(actor:, session:, evidence:, public_id: totp.public_id) },
    ]
    ready = Queue.new
    start = Queue.new
    AppZenithRecord.connection_pool.release_connection
    RpBaseAppRecord.connection_pool.release_connection
    workers = calls.map { |call| removal_worker(call, ready, start) }
    backends = Timeout.timeout(10) { Array.new(3) { ready.pop } }
    3.times { start << true }
    results = Timeout.timeout(10) { workers.map(&:value) }

    assert_equal 3, backends.uniq.size
    assert_includes results, :blocked
    assert_predicate StepUpAvailableMethods.call(@actor.reload), :any?
  ensure
    workers&.size&.times { start << true }
    workers&.each(&:join)
    ClientEmail.where(user_id: @actor.id).delete_all if @actor
    ClientContactAuditOutbox.where(owner_ref: @actor&.public_id).delete_all if @actor
  end

  def removal_worker(call, ready, start)
    Thread.new do
      AppZenithRecord.connection_pool.with_connection(prevent_permanent_checkout: true) do |connection|
        connection.execute("SET lock_timeout = '15s'")
        actor = Client.find(@actor.id)
        session = RpBaseAppSession.find(@session.id)
        ready << connection.select_value("SELECT pg_backend_pid()")
        start.pop
        call.call(actor, session)
      end
    end
  end

  test "current evidence on the passkey delete route cannot remove the last usable method" do
    passkey = PasskeyRegistrationOperation.call!(
      actor: @actor, passkey_class: ClientPasskey, signed_record: "last-method fixture #{SecureRandom.uuid}",
      audit: { event_type: "passkey.registered.settings", surface: "app" },
      attributes: { webauthn_id: SecureRandom.uuid, public_key: "last-method", uv_verified_at: @now },
    )
    @step_up = RpStepUpState.create!(
      public_id: PublicId.generate, rp_session: @session,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:last-method", issuer: @anchor.issuer, realm: "APP",
      client_id: @anchor.client_id, return_target: "/identity/passkeys", initiating_generation: 0,
      state_id: RpStepUpStateStatus::PENDING, expires_at: @now + 10.minutes,
    )
    RpBaseAppSessionStepUpEvidence.create!(
      rp_session: @session, rp_step_up_state: @step_up, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["passkey"], auth_time: @now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
    @session.update!(visa_status_valid_until: @now + 300.seconds)
    browser = ActionDispatch::Integration::Session.new(Rails.application)
    browser.host!(ENV.fetch("PUBLIC_BASE_SERVICE_URL"))
    browser.https!
    browser.cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = @session.public_id
    path = Rails.application.routes.url_helpers.base_app_identity_passkey_path(passkey.public_id, ri: "jp")

    assert_no_difference "ClientPasskeyAuditOutbox.count" do
      browser.delete(path)

      assert_equal 422, browser.response.status
    end
    assert ClientPasskey.active.exists?(passkey.id)
  end
end

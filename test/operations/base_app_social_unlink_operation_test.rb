# frozen_string_literal: true

require "test_helper"
require "timeout"

class BaseAppSocialUnlinkOperationTest < ActionDispatch::IntegrationTest
  self.use_transactional_tests = false
  self.fixture_table_names = []

  setup do
    @actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    @cell = RpCellBinding.fetch("rp_base_app")
    client = OidcClientRegistry.find!(@cell.client_id)
    @issuer = rp_test_issuer_for(client)
    @sid = SecureRandom.uuid
    @now = RpBaseAppRecord.database_now
    @session = seed_rp_cell_session(
      cell: @cell, issuer: @issuer, subject: @actor.public_id, sid: @sid, absolute_expires_at: @now + 1.hour,
    )
    @anchor = RpBaseAppOpSessionBinding.find(@session.op_session_binding_id)
    @binding = RpBaseAppIdentityBinding.find(@anchor.identity_binding_id)
    @state = RpStepUpState.create!(
      public_id: SecureRandom.alphanumeric(21), rp_session: @session,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:social-unlink-test", issuer: @issuer, realm: "APP",
      client_id: @cell.client_id, return_target: "/identity/social/google", initiating_generation: 0,
      state_id: RpStepUpStateStatus::PENDING, expires_at: @now + 10.minutes,
    )
    @stored_evidence = RpBaseAppSessionStepUpEvidence.create!(
      rp_session: @session, rp_step_up_state: @state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["email"], auth_time: @now.to_i - 299, id_token_jti_digest: SecureRandom.hex(32),
    )
    @evidence = StepUpEvidenceValue.new(
      acr: @stored_evidence.acr, amr: @stored_evidence.amr, auth_time: @stored_evidence.auth_time,
      sid: @sid, sub: @actor.public_id, client_id: @cell.client_id, aud: [client.aud],
      jti: @stored_evidence.id_token_jti_digest,
    )
    @google = ClientExternalIdentity.create!(
      client: @actor, provider: "google", issuer: "https://accounts.google.com", subject: @actor.public_id,
      audience: "google-client", verification_authority: "verified-ceremony", verified_at: @now,
    )
    # The unlink route verifies stealth Turnstile before the writer; these tests exercise the writer.
    TurnstileVerifierStub.challenge_enabled = true
    TurnstileVerifierStub.challenge_response = { "success" => true }
  end

  teardown do
    TurnstileVerifierStub.challenge_enabled = false
    TurnstileVerifierStub.challenge_response = nil
    if @actor
      ClientChronicle.where(subject_type: "Client", subject_id: @actor.id.to_s).delete_all
      ClientSocialAuditOutbox.where(owner_ref: @actor.public_id).delete_all
      ClientExternalIdentity.where(client_id: @actor.id).delete_all
      ClientEmail.where(user_id: @actor.id).delete_all
      ClientTelephone.where(user_id: @actor.id).delete_all
      passkeys = ClientPasskey.where(user_id: @actor.id)
      ClientPasskeyCredentialRecord.where(client_passkey_id: passkeys.select(:id)).delete_all
      passkeys.delete_all
      Client.where(id: @actor.id).delete_all
    end
    if @session
      RpBaseAppSessionStepUpEvidence.where(rp_session_id: @session.id).delete_all
      RpStepUpState.where(id: @state.id).delete_all if @state
      RpBaseAppSession.where(id: @session.id).delete_all
      RpBaseAppOpSessionBinding.where(id: @anchor.id).delete_all if @anchor
      if @binding
        RpBaseAppIdentityBinding.where(id: @binding.id).delete_all
        RpBaseAppPrincipal.where(id: @binding.principal_id).delete_all
      end
    end
  end

  test "fresh evidence and a verified email let independent requests release only Google once" do
    @actor.client_emails.create!(
      address: "#{@actor.public_id}@example.com", user_email_status_id: ClientEmailStatus::VERIFIED,
      binding_finalized_at: @now,
    )
    apple = ClientExternalIdentity.create!(
      client: @actor, provider: "apple", issuer: "https://appleid.apple.com", subject: @actor.public_id,
      audience: "apple-client", verification_authority: "verified-ceremony", verified_at: @now,
    )
    actor_id = @actor.id
    session_id = @session.id
    evidence = @evidence
    ready = Queue.new
    start = Queue.new
    ActiveRecord::Base.connection_handler.clear_active_connections!
    results =
      RpBaseAppRecord.stub(:database_now, @now) do
        workers =
          Array.new(2) do
            Thread.new do
              AppZenithRecord.connection_pool.with_connection do
                RpBaseAppRecord.connection_pool.with_connection do
                  actor = Client.find(actor_id)
                  session = RpBaseAppSession.find(session_id)
                  ready << true
                  start.pop
                  BaseAppSocialUnlinkOperation.call(actor:, session:, evidence:, provider: "google")
                end
              end
            end
          end
        begin
          2.times { Timeout.timeout(10) { ready.pop } }
        ensure
          2.times { start << true }
          workers.each(&:join)
        end
        workers.map(&:value)
      end

    assert_equal %i(no_binding unlinked), results.sort
    assert_equal "unlinked", @google.reload.state
    assert_predicate @google.released_at, :present?
    assert_predicate apple.reload, :active?
    assert @session.reload.active?(now: @now)
    assert_equal ["unlinked"], ClientSocialAuditOutbox.where(identity_ref: @google.id.to_s).pluck(:event_name)
  end

  test "the confirmation POST releases the binding and returns to the provider page" do
    original_forgery_protection = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host!(host)
    https!
    @google.update!(state: "account_deleted")
    @session.update!(visa_status_valid_until: @now + 300.seconds)
    @stored_evidence.update!(auth_time: @now.to_i)
    cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = @session.public_id
    get(edit_base_app_identity_social_path("google", ri: "jp"))

    assert_response :ok
    token = css_select('meta[name="csrf-token"]').sole["content"]
    origin = request.base_url
    path = base_app_identity_social_path("google", ri: "jp")
    RpBaseAppRecord.stub(:database_now, @now) do
      post(
        path, params: { _method: "delete", authenticity_token: token },
              headers: { "Sec-Fetch-Site" => "same-origin", "Origin" => origin },
      )
    end

    assert_response :see_other
    assert_redirected_to path
    assert_equal "unlinked", @google.reload.state
    assert_equal ["unlinked"], ClientSocialAuditOutbox.where(identity_ref: @google.id.to_s).pluck(:event_name)
    assert_equal 1, ClientChronicle.where(
      subject_type: "Client", subject_id: @actor.id.to_s, event_id: ClientChronicleEvent::SOCIAL_UNLINKED,
    ).count
    assert @session.reload.active?(now: @now)
  ensure
    ActionController::Base.allow_forgery_protection = original_forgery_protection
  end

  %i(configured eligible recovery).each do |state|
    test "the unlink route reaches the real writer with current evidence for #{state} clients" do
      case state
      when :configured
        ClientEmail.create!(
          user: @actor, address: "#{@actor.public_id}@example.com",
          user_email_status_id: ClientEmailStatus::VERIFIED, binding_finalized_at: @now,
        )
      when :recovery
        ClientPasskey.create!(
          user: @actor, webauthn_id: SecureRandom.uuid, public_key: "retired-matrix-key",
          status_id: ClientPasskeyStatus::REVOKED,
        )
      end
      @google.update!(state: "account_deleted")
      @session.update!(visa_status_valid_until: @now + 300.seconds)
      @stored_evidence.update!(auth_time: @now.to_i)
      host! ENV.fetch("PUBLIC_BASE_SERVICE_URL")
      https!
      cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = @session.public_id
      path = base_app_identity_social_path("google", ri: "jp")

      assert_difference "ClientSocialAuditOutbox.count", 1 do
        delete(path)

        assert_redirected_to path, status: :see_other
      end
      assert_equal "unlinked", @google.reload.state
    end
  end

  test "without another confirmed sign-in path, an active provider remains bound" do
    RpBaseAppRecord.stub(:database_now, @now) do
      assert_equal :blocked, BaseAppSocialUnlinkOperation.call(
        actor: @actor, session: @session, evidence: @evidence, provider: "google",
      )
    end

    assert_predicate @google.reload, :active?
    assert_not ClientSocialAuditOutbox.exists?(identity_ref: @google.id.to_s)
  end

  test "unlink is refused when a confirmed Secret would be the only other way to sign in" do
    @actor.client_telephones.create!(
      number: "+819012345684", user_identity_telephone_status_id: ClientTelephoneStatus::VERIFIED,
      binding_finalized_at: @now,
    )
    issuance = ClientSecretIssuance.create!(
      client: @actor, origin_operation_id: SecureRandom.uuid, origin: "manual", attempt_number: 1,
      browser_session_ref: "social-unlink-secret", planned_count: 1, expires_at: @now + 5.minutes,
      presented_at: @now - 1.minute, confirmed_at: @now,
    )
    secret = ClientSecretCredential.create!(
      client: @actor, issuance:, name: "Social unlink Secret",
      password_digest: Argon2::Password.create(SecureRandom.base58(32)), confirmed_at: @now,
    )

    RpBaseAppRecord.stub(:database_now, @now) do
      assert_equal :blocked, BaseAppSocialUnlinkOperation.call(
        actor: @actor, session: @session, evidence: @evidence, provider: "google",
      )
    end

    assert_predicate @google.reload, :active?
    assert_not ClientSocialAuditOutbox.exists?(identity_ref: @google.id.to_s)
  ensure
    ClientSecretCredential.where(id: secret.id).delete_all if secret
    ClientSecretIssuance.where(id: issuance.id).delete_all if issuance
  end

  test "unlink requires a verified contact even with a signed passkey record" do
    passkey = @actor.client_passkeys.create!(
      webauthn_id: SecureRandom.uuid, public_key: "social-unlink-key", uv_verified_at: @now,
    )

    RpBaseAppRecord.stub(:database_now, @now) do
      assert_equal :blocked, BaseAppSocialUnlinkOperation.call(
        actor: @actor, session: @session, evidence: @evidence, provider: "google",
      )
      ClientPasskeyCredentialRecord.create!(
        client_passkey: passkey, credential_record_jwt: "signed-fixture",
        credential_record_digest: SecureRandom.hex(32), version: 1, created_at: @now,
      )

      assert_equal :blocked, BaseAppSocialUnlinkOperation.call(
        actor: @actor, session: @session, evidence: @evidence, provider: "google",
      )
      assert_predicate @google.reload, :active?

      @actor.client_telephones.create!(
        number: "+819012345681", user_identity_telephone_status_id: ClientTelephoneStatus::VERIFIED,
        binding_finalized_at: @now,
      )

      assert_equal :unlinked, BaseAppSocialUnlinkOperation.call(
        actor: @actor, session: @session, evidence: @evidence, provider: "google",
      )
    end

    assert_equal "unlinked", @google.reload.state
  end

  test "revocation committing while unlink waits on the RP binding refuses the write" do
    @google.update!(state: "consent_revoked")
    locked = Queue.new
    release = Queue.new
    revocation =
      Thread.new do
        RpBaseAppRecord.connection_pool.with_connection do
          RpBaseAppRecord.transaction do
            session = RpBaseAppSession.find(@session.id)
            session.revoke_for_sign_out!
            locked << true
            release.pop
          end
        end
      end
    Timeout.timeout(10) { locked.pop }
    start = Queue.new
    unlink =
      Thread.new do
        AppZenithRecord.connection_pool.with_connection do
          RpBaseAppRecord.connection_pool.with_connection do
            actor = Client.find(@actor.id)
            session = RpBaseAppSession.find(@session.id)
            start << RpBaseAppRecord.lease_connection.raw_connection.backend_pid
            RpBaseAppRecord.stub(:database_now, @now) do
              BaseAppSocialUnlinkOperation.call(actor:, session:, evidence: @evidence, provider: "google")
            end
          end
        end
      end
    waiting_pid = Timeout.timeout(10) { start.pop }
    Timeout.timeout(1) do
      until RpBaseAppRecord.lease_connection.raw_connection.exec_params(
        "SELECT cardinality(pg_blocking_pids($1::integer))", [waiting_pid],
      ).getvalue(0, 0).to_i.positive?
        Thread.pass
      end
    end
    release << true

    assert_equal :verification_required, unlink.value
    assert_not @session.reload.active?(now: RpBaseAppRecord.database_now)
    assert_nil @google.reload.released_at
    assert_not ClientSocialAuditOutbox.exists?(identity_ref: @google.id.to_s)
  ensure
    release << true if release
    revocation&.value
    unlink&.join
  end

  test "a settings confirmation waiting for unlink cannot restore the released subject" do
    @actor.client_emails.create!(
      address: "#{@actor.public_id}@example.com", user_email_status_id: ClientEmailStatus::VERIFIED,
      binding_finalized_at: @now,
    )
    attempt, browser_binding, result_ref = pending_google_link
    outcome =
      while_unlink_holds_client_lock do
        RpSocialLinkFinalizer.call(
          actor: Client.find(@actor.id), rp_session: RpBaseAppSession.find(@session.id), browser_binding:,
          flow_id: attempt.public_id, flow_version: 2, result_ref:,
        )
      end

    assert_equal :refused, outcome.status
    assert_equal "unlinked", @google.reload.state
    assert_equal "refused", attempt.reload.state
    assert_not ClientExternalIdentity.effective_binding.exists?(client_id: @actor.id, provider: "google")
    assert_equal ["unlinked"], ClientSocialAuditOutbox.where(owner_ref: @actor.public_id).pluck(:event_name)
  end

  test "passkey removal waiting for unlink preserves the only remaining sign-in method" do
    passkey = @actor.client_passkeys.create!(
      webauthn_id: SecureRandom.uuid, public_key: "social-unlink-key", uv_verified_at: @now,
    )
    ClientPasskeyCredentialRecord.create!(
      client_passkey: passkey, credential_record_jwt: "signed-fixture",
      credential_record_digest: SecureRandom.hex(32), version: 1, created_at: @now,
    )
    @actor.client_telephones.create!(
      number: "+819012345682", user_identity_telephone_status_id: ClientTelephoneStatus::VERIFIED,
      binding_finalized_at: @now,
    )
    outcome =
      while_unlink_holds_client_lock do
        BaseAppPasskeyRemoval.call(
          actor: Client.find(@actor.id), session: RpBaseAppSession.find(@session.id),
          evidence: @evidence, public_id: passkey.public_id,
        )
      end

    assert_equal :blocked, outcome
    assert_equal "unlinked", @google.reload.state
    assert ClientPasskey.active.exists?(id: passkey.id)
    assert_not ClientPasskeyAuditOutbox.exists?(actor_ref: @actor.public_id, event_type: "passkey.removed")
  ensure
    ClientPasskeyAuditOutbox.where(actor_ref: @actor.public_id).delete_all if @actor
  end

  test "sign out remains effective when it follows the unlink commit" do
    @google.update!(state: "account_deleted")
    recorded = Queue.new
    finish = Queue.new
    subscriber =
      ActiveSupport::Notifications.subscribe("sql.active_record") do |_name, _start, _end, _id, payload|
        next unless payload[:sql].start_with?('INSERT INTO "client_social_audit_outboxes"')

        recorded << true
        finish.pop
      end
    RpBaseAppRecord.stub(:database_now, @now) do
      unlink =
        Thread.new do
          AppZenithRecord.connection_pool.with_connection do
            RpBaseAppRecord.connection_pool.with_connection do
              BaseAppSocialUnlinkOperation.call(
                actor: Client.find(@actor.id), session: RpBaseAppSession.find(@session.id),
                evidence: @evidence, provider: "google",
              )
            end
          end
        end
      Timeout.timeout(10) { recorded.pop }
      start = Queue.new
      revocation =
        Thread.new do
          RpBaseAppRecord.connection_pool.with_connection do
            session = RpBaseAppSession.find(@session.id)
            start << RpBaseAppRecord.lease_connection.raw_connection.backend_pid
            session.revoke_for_sign_out!
          end
        end
      waiting_pid = Timeout.timeout(10) { start.pop }
      Timeout.timeout(1) do
        until RpBaseAppRecord.lease_connection.raw_connection.exec_params(
          "SELECT cardinality(pg_blocking_pids($1::integer))", [waiting_pid],
        ).getvalue(0, 0).to_i.positive?
          Thread.pass
        end
      end
      finish << true

      assert_equal :unlinked, unlink.value
      assert revocation.value
    ensure
      finish << true
      unlink&.join
      revocation&.join
    end

    assert_not @session.reload.active?(now: RpBaseAppRecord.database_now)
    assert_equal ["unlinked"], ClientSocialAuditOutbox.where(identity_ref: @google.id.to_s).pluck(:event_name)
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
  end

  test "a lost acknowledgement after the database commit resolves from the release and audit receipt" do
    @google.update!(state: "account_deleted")
    transaction = RpBaseAppRecord.method(:transaction)
    interrupted_commit =
      lambda do |&block|
        transaction.call(&block)
        raise ActiveRecord::ConnectionNotEstablished, "synthetic lost acknowledgement"
      end

    RpBaseAppRecord.stub(:database_now, @now) do
      RpBaseAppRecord.stub(:transaction, interrupted_commit) do
        assert_equal :unlinked, BaseAppSocialUnlinkOperation.call(
          actor: @actor, session: @session, evidence: @evidence, provider: "google",
        )
      end
      assert_equal :no_binding, BaseAppSocialUnlinkOperation.call(
        actor: @actor, session: @session, evidence: @evidence, provider: "google",
      )
    end

    assert_equal "unlinked", @google.reload.state
    assert_equal ["unlinked"], ClientSocialAuditOutbox.where(identity_ref: @google.id.to_s).pluck(:event_name)
  end

  test "another client's evidence and session cannot release the owner's binding" do
    another = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)

    RpBaseAppRecord.stub(:database_now, @now) do
      assert_equal :verification_required, BaseAppSocialUnlinkOperation.call(
        actor: another, session: @session, evidence: @evidence, provider: "google",
      )
    end

    assert_predicate @google.reload, :active?
    assert_not ClientSocialAuditOutbox.exists?(identity_ref: @google.id.to_s)
  ensure
    Client.where(id: another.id).delete_all if another
  end

  test "fresh evidence from an unapproved method cannot release a binding" do
    @google.update!(state: "account_deleted")
    @stored_evidence.update!(amr: ["pwd"])

    RpBaseAppRecord.stub(:database_now, @now) do
      assert_equal :verification_required, BaseAppSocialUnlinkOperation.call(
        actor: @actor, session: @session, evidence: @evidence.with(amr: ["pwd"]), provider: "google",
      )
    end

    assert_nil @google.reload.released_at
    assert_not ClientSocialAuditOutbox.exists?(identity_ref: @google.id.to_s)
  end

  test "expired evidence and a previously revoked RP session both refuse a provider-revoked binding" do
    @google.update!(state: "consent_revoked")
    [@now + 1.second, @now + 2.seconds].each do |clock|
      RpBaseAppRecord.stub(:database_now, clock) do
        assert_equal :verification_required, BaseAppSocialUnlinkOperation.call(
          actor: @actor, session: @session, evidence: @evidence, provider: "google",
        )
      end
    end

    assert @session.revoke_for_sign_out!
    RpBaseAppRecord.stub(:database_now, @now) do
      assert_equal :verification_required, BaseAppSocialUnlinkOperation.call(
        actor: @actor, session: @session, evidence: @evidence, provider: "google",
      )
    end
    assert_nil @google.reload.released_at
    assert_not ClientSocialAuditOutbox.exists?(identity_ref: @google.id.to_s)
  end

  private

  def while_unlink_holds_client_lock(&)
    recorded = Queue.new
    finish = Queue.new
    starting = Queue.new
    begin_unlink = Queue.new
    unlink = nil
    competing = nil
    subscriber =
      ActiveSupport::Notifications.subscribe("sql.active_record") do |_name, _start, _end, _id, payload|
        next unless Thread.current == unlink && payload[:sql].start_with?('INSERT INTO "client_social_audit_outboxes"')

        recorded << true
        finish.pop
      end
    ActiveRecord::Base.connection_handler.clear_active_connections!
    RpBaseAppRecord.stub(:database_now, @now) do
      unlink =
        Thread.new do
          begin_unlink.pop
          AppZenithRecord.connection_pool.with_connection do
            RpBaseAppRecord.connection_pool.with_connection do
              BaseAppSocialUnlinkOperation.call(
                actor: Client.find(@actor.id), session: RpBaseAppSession.find(@session.id),
                evidence: @evidence, provider: "google",
              )
            end
          end
        end
      begin_unlink << true
      Timeout.timeout(10) { recorded.pop }
      competing = run_competing_request(starting, &)
      wait_for_principal_lock(Timeout.timeout(10) { starting.pop })
      finish << true

      assert_equal :unlinked, Timeout.timeout(10) { unlink.value }
      Timeout.timeout(10) { competing.value }
    end
  ensure
    finish << true if finish
    unlink&.join(10)
    competing&.join(10)
    ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
  end

  def run_competing_request(starting)
    Thread.new do
      AppZenithRecord.connection_pool.with_connection do |connection|
        RpBaseAppRecord.connection_pool.with_connection do
          starting << connection.raw_connection.backend_pid
          yield
        end
      end
    end
  end

  def wait_for_principal_lock(pid)
    connection = AppZenithRecord.lease_connection.raw_connection
    Timeout.timeout(10) do
      until connection.exec_params(
        "SELECT cardinality(pg_blocking_pids($1::integer))", [pid],
      ).getvalue(0, 0).to_i.positive?
        Thread.pass
      end
    end
  end

  def pending_google_link
    browser_binding = SecureRandom.urlsafe_base64(32)
    reference = SecureRandom.urlsafe_base64(32)
    attempt = RpSocialLinkAttempt.create!(
      rp_session: @session, public_id: PublicId.generate, provider: "google", state: "issued",
      expires_at: @now + 10.minutes,
      browser_binding_digest: RpSocialLinkReferencesValue.browser_digest(browser_binding),
      attempt_ref_digest: RpSocialLinkReferencesValue.attempt_digest(reference),
    )
    claims = { "attempt_ref" => reference, "exp" => @now.to_i + 60 }
    RpSocialLinkExchangeOperation.call(claims: claims.merge("operation" => "settings_social_link_admission"))
    result = RpSocialLinkExchangeOperation.call(
      claims: claims.merge(
        "operation" => "settings_social_link_candidate", "sub" => @actor.public_id, "provider" => "google",
        "outcome" => "verified", "provider_issuer" => @google.issuer, "provider_subject" => @google.subject,
        "provider_audience" => @google.audience,
      ),
    )
    [attempt, browser_binding, result.attributes.fetch(:result_ref)]
  end
end

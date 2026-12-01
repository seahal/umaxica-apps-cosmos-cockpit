# frozen_string_literal: true

require "test_helper"

class RpFirstMethodEnrollmentTest < ActiveSupport::TestCase
  setup do
    @client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    @session = seed_rp_browser_session(
      client: OidcClientRegistry.find!("base-app-ww"), actor: @client,
      sid: SecureRandom.uuid, absolute_expires_at: 1.hour.from_now,
    )
    @browser = SecureRandom.urlsafe_base64(32)
    @ceremony = SecureRandom.hex(32)
    @address = "enrollment-#{SecureRandom.hex(8)}@example.test"
  end

  test "retries are bound to the same ceremony, client and browser and install only one verified email" do
    reference = issue("email")

    assert reference
    assert_equal reference, issue("email")
    assert_nil admit(reference, "totp")
    assert_equal @client.public_id, admit(reference, "email").fetch("sub")
    assert_equal @client.public_id, admit(reference, "email").fetch("sub")
    assert_nil admit(reference, "email", ceremony: SecureRandom.hex(32))
    assert_nil email_candidate(reference, subject: PublicId.generate)
    result_ref = email_candidate(reference).fetch("result_ref")

    assert_equal result_ref, email_candidate(reference).fetch("result_ref")
    assert_nil email_candidate(reference, email: "changed@example.test")
    assert_not complete("totp", result_ref)
    assert_not complete("email", result_ref, browser: SecureRandom.urlsafe_base64(32))

    other_actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    other_session = seed_rp_browser_session(
      client: OidcClientRegistry.find!("base-app-ww"), actor: @client,
      sid: SecureRandom.uuid, absolute_expires_at: 1.hour.from_now,
    )

    assert_no_difference ["ClientEmail.count", "ClientContactAuditOutbox.count"] do
      assert_not complete("email", result_ref, actor: other_actor)
      assert_not complete("email", result_ref, session: other_session)
    end

    assert_difference ["ClientEmail.count", "ClientContactAuditOutbox.count"], 1 do
      assert complete("email", result_ref)
      assert complete("email", result_ref)
    end
    assert_equal ClientEmailStatus::VERIFIED, @client.client_emails.sole.user_email_status_id
    assert_equal @address, @client.client_emails.sole.address
    assert_equal "completed", ClientFirstMethodEnrollment.find_by!(client: @client).state
    assert_nil issue("totp")
  end

  test "changing security mode or revoking the session after proof refuses the write" do
    reference = issue("email")
    admit(reference, "email")
    result_ref = email_candidate(reference).fetch("result_ref")
    @client.update!(security_mode_id: SecurityModeConfigurable::ADVANCED)

    assert_not complete("email", result_ref)
    @client.update!(security_mode_id: SecurityModeConfigurable::NORMAL)
    @session.update!(revoked_at: RpBaseAppRecord.database_now)

    assert_not complete("email", result_ref)
    assert_empty @client.client_emails
  end

  test "first-method admission rejects a different actor or an unrelated RP session" do
    other_actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    other_session = seed_rp_browser_session(
      client: OidcClientRegistry.find!("base-app-ww"), actor: other_actor,
      sid: SecureRandom.uuid, absolute_expires_at: 1.hour.from_now,
    )

    assert_no_difference "ClientFirstMethodEnrollment.count" do
      assert_nil issue("email", actor: other_actor)
      assert_nil issue("email", session: other_session)
    end
  end

  test "an administrative invalidation after admission prevents later proof" do
    reference = issue("email")
    admit(reference, "email")
    evidence = RpBaseAppSessionAuthenticationEvidence.find_by!(rp_session_id: @session.id)
    @client.update!(token_valid_after_at: Time.zone.at(evidence.auth_time + 1))

    assert_nil email_candidate(reference)
    assert_empty @client.client_emails
  end

  test "competing TOTP and email proofs can install only the first committed method" do
    reference = issue("email")
    admit(reference, "email")
    email_result = email_candidate(reference).fetch("result_ref")
    totp = issue("totp")
    admit(totp, "totp")
    seed = ROTP::Base32.random_base32
    proof_time = Client.database_now.to_i.div(30) * 30
    result = RpFirstMethodEnrollment.exchange(
      claims: { "operation" => "first_totp_candidate",
                "attempt_ref" => totp,
                "cer" => @ceremony,
                "sub" => @client.public_id,
                "totp_seed" => seed,
                "totp_at" => proof_time, },
    )

    other_actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    other_session = seed_rp_browser_session(
      client: OidcClientRegistry.find!("base-app-ww"), actor: @client,
      sid: SecureRandom.uuid, absolute_expires_at: 1.hour.from_now,
    )

    assert_no_difference "ClientTotpCredential.count" do
      assert_not complete("totp", result.fetch("result_ref"), actor: other_actor)
      assert_not complete("totp", result.fetch("result_ref"), session: other_session)
    end

    assert_difference "ClientTotpCredential.count", 1 do
      assert complete("totp", result.fetch("result_ref"))
      assert complete("totp", result.fetch("result_ref"))
    end
    credential = ClientTotpCredential.find_by!(user_id: @client.id)
    replay = ClientAuthenticationProofCommitter.call!(
      claims: {
        "operation" => "step_up_totp_verify",
        "sub" => @client.public_id,
        "credential_ref" => credential.public_id,
        "otp_code" => ROTP::TOTP.new(seed).at(proof_time),
        "jti" => SecureRandom.uuid,
        "exp" => 1.minute.from_now.to_i,
      },
    )

    assert_equal "not_active", replay.status
    assert_equal 1, credential.reload.otp_attempts_count
    assert_not complete("email", email_result)
    assert_empty @client.client_emails
  end

  private

  def issue(method, actor: @client, session: @session)
    RpFirstMethodEnrollment.issue(actor:, session:, method:, browser_binding: @browser)
  end

  def admit(reference, method, ceremony: @ceremony)
    RpFirstMethodEnrollment.exchange(
      claims: { "operation" => "first_method_admission",
                "attempt_ref" => reference,
                "method" => method,
                "cer" => ceremony, },
    )
  end

  def email_candidate(reference, email: @address, subject: @client.public_id)
    RpFirstMethodEnrollment.exchange(
      claims: { "operation" => "first_email_candidate",
                "attempt_ref" => reference,
                "cer" => @ceremony,
                "sub" => subject,
                "email" => email, },
    )
  end

  def complete(method, reference, browser: @browser, actor: @client, session: @session)
    RpFirstMethodEnrollment.complete(actor:, session:, method:, browser_binding: browser, reference:)
  end
end

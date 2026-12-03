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

  test "a proved attempt whose completion failed is not handed out again" do
    reference = issue("totp")
    admit(reference, "totp")
    totp_candidate(reference)

    retry_reference = issue("totp")

    assert retry_reference
    assert_not_equal reference, retry_reference
  end

  test "an issued attempt is reused until it is proved" do
    reference = issue("totp")

    assert_equal reference, issue("totp")
    admit(reference, "totp")

    assert_equal reference, issue("totp")
  end

  test "an additional TOTP needs an existing method and completes as an addition" do
    assert_nil issue("totp", purpose: "addition")
    assert_nil issue("email", purpose: "addition")

    install_totp

    assert_nil issue("totp")
    reference = issue("totp", purpose: "addition")

    assert reference
    admit_addition(reference)
    result_ref = totp_candidate(reference, operation: "settings_totp_candidate").fetch("result_ref")

    assert_difference "ClientTotpCredential.count", 1 do
      assert_equal "addition", complete("totp", result_ref)
      assert_equal "addition", complete("totp", result_ref)
    end
    assert_equal 2, ClientTotpCredential.slot_consuming.where(user_id: @client.id).count
  end

  test "email and telephone additions start after Step-Up and telephone is never a first method" do
    assert_nil issue("telephone")
    assert_nil issue("telephone", purpose: "addition")

    install_totp

    assert_nil issue("telephone")
    email_reference = issue("email", purpose: "addition")
    telephone_reference = issue("telephone", purpose: "addition", browser: SecureRandom.urlsafe_base64(32))

    assert email_reference
    assert telephone_reference
    assert_equal [%w(email addition), %w(telephone addition)],
                 ClientFirstMethodEnrollment.where(client: @client).order(:method_name).pluck(:method_name, :purpose)
  end

  test "addition starts stay within two slot-consuming TOTPs including open attempts" do
    install_totp

    assert issue("totp", purpose: "addition")
    assert_nil issue("totp", purpose: "addition", browser: SecureRandom.urlsafe_base64(32))

    ClientFirstMethodEnrollment.where(client: @client).update_all(expires_at: 1.minute.ago)

    assert issue("totp", purpose: "addition", browser: SecureRandom.urlsafe_base64(32))
  end

  test "deleted and revoked TOTPs release their addition slot" do
    first = install_totp
    second = install_totp

    assert_nil issue("totp", purpose: "addition")
    first.update!(user_identity_totp_credential_status_id: ClientTotpCredentialStatus::DELETED)

    assert issue("totp", purpose: "addition")
    ClientFirstMethodEnrollment.where(client: @client).update_all(expires_at: 1.minute.ago)
    second.update!(user_identity_totp_credential_status_id: ClientTotpCredentialStatus::REVOKED)
    install_totp

    assert issue("totp", purpose: "addition", browser: SecureRandom.urlsafe_base64(32))
  end

  test "an addition cannot commit beyond the slot limit reached after its start" do
    install_totp
    reference = issue("totp", purpose: "addition")
    admit_addition(reference)
    result_ref = totp_candidate(reference, operation: "settings_totp_candidate").fetch("result_ref")
    install_totp

    assert_no_difference "ClientTotpCredential.count" do
      assert_not complete("totp", result_ref)
    end
  end

  test "an addition cannot be admitted or proved by a first-method result" do
    first = issue("totp")
    install_totp
    reference = issue("totp", purpose: "addition")

    assert_nil admit(reference, "totp")
    assert_nil totp_candidate(reference)
    assert_nil admit_addition(first)
    assert admit_addition(reference)
    assert totp_candidate(reference, operation: "settings_totp_candidate")
  end

  test "an inactive TOTP consumes an addition slot and nothing does not" do
    install_totp.update!(user_identity_totp_credential_status_id: ClientTotpCredentialStatus::INACTIVE)
    ClientTotpCredential.create!(
      user: @client, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::NOTHING,
      private_key: ROTP::Base32.random_base32,
    )

    assert issue("totp", purpose: "addition")
    assert_nil issue("totp", purpose: "addition", browser: SecureRandom.urlsafe_base64(32))
  end

  test "a passkey holder adds an email after step-up and that email resolves for passkey sign-in" do
    ClientPasskey.create!(user: @client, webauthn_id: SecureRandom.urlsafe_base64(32), public_key: "test-public-key")
    reference = issue("email", purpose: "addition")

    assert reference
    assert RpFirstMethodEnrollment.exchange(
      claims: { "operation" => "settings_email_admission", "attempt_ref" => reference, "cer" => @ceremony },
    )
    result_ref = RpFirstMethodEnrollment.exchange(
      claims: { "operation" => "settings_email_candidate",
                "attempt_ref" => reference,
                "cer" => @ceremony,
                "sub" => @client.public_id,
                "email" => @address, },
    ).fetch("result_ref")

    assert_equal "addition", complete("email", result_ref)
    assert_equal @client.id, ClientSecretIdentityResolverQuery.call(identifier: @address).id
    assert_equal ClientEmailStatus::VERIFIED, @client.client_emails.effective_binding.sole.user_email_status_id
  end

  test "an email holder adds a telephone after step-up and that number resolves for passkey sign-in" do
    reference = issue("email")
    admit(reference, "email")
    complete("email", email_candidate(reference).fetch("result_ref"))
    ClientPasskey.create!(user: @client, webauthn_id: SecureRandom.urlsafe_base64(32), public_key: "test-public-key")
    number = "+819012345678"
    telephone = issue("telephone", purpose: "addition")

    assert telephone
    assert RpFirstMethodEnrollment.exchange(
      claims: { "operation" => "settings_telephone_admission", "attempt_ref" => telephone, "cer" => @ceremony },
    )
    result_ref = RpFirstMethodEnrollment.exchange(
      claims: { "operation" => "settings_telephone_candidate",
                "attempt_ref" => telephone,
                "cer" => @ceremony,
                "sub" => @client.public_id,
                "telephone" => number, },
    ).fetch("result_ref")

    assert_equal "addition", complete("telephone", result_ref)
    assert_equal @client.id, ClientSecretIdentityResolverQuery.call(identifier: number).id
  end

  test "addition is refused without a step-up method and an expired proof cannot be replayed" do
    assert_nil issue("email", purpose: "addition")
    assert_nil issue("telephone", purpose: "addition")
    install_totp
    reference = issue("email", purpose: "addition")
    RpFirstMethodEnrollment.exchange(
      claims: { "operation" => "settings_email_admission", "attempt_ref" => reference, "cer" => @ceremony },
    )
    result_ref = RpFirstMethodEnrollment.exchange(
      claims: { "operation" => "settings_email_candidate",
                "attempt_ref" => reference,
                "cer" => @ceremony,
                "sub" => @client.public_id,
                "email" => @address, },
    ).fetch("result_ref")
    ClientFirstMethodEnrollment.where(client: @client, purpose: "addition")
      .update_all(expires_at: ClientFirstMethodEnrollment.database_now - 1.second)

    assert_no_difference "ClientEmail.count" do
      assert_not complete("email", result_ref)
    end
  end

  test "a concurrent addition loses when another client already owns the destination" do
    owner = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    ClientEmail.create!(
      user: owner, address: @address, user_email_status_id: ClientEmailStatus::VERIFIED,
      binding_finalized_at: ClientEmail.database_now,
    )
    install_totp
    reference = issue("email", purpose: "addition")
    RpFirstMethodEnrollment.exchange(
      claims: { "operation" => "settings_email_admission", "attempt_ref" => reference, "cer" => @ceremony },
    )
    result_ref = RpFirstMethodEnrollment.exchange(
      claims: { "operation" => "settings_email_candidate",
                "attempt_ref" => reference,
                "cer" => @ceremony,
                "sub" => @client.public_id,
                "email" => @address, },
    ).fetch("result_ref")

    assert_no_difference "ClientEmail.effective_binding.count" do
      assert_not complete("email", result_ref)
    end
    assert_equal owner.id, ClientSecretIdentityResolverQuery.call(identifier: @address).id
  end

  private

  def issue(method, actor: @client, session: @session, purpose: "first_method", browser: @browser)
    RpFirstMethodEnrollment.issue(actor:, session:, method:, browser_binding: browser, purpose:)
  end

  def install_totp
    ClientTotpCredential.create_for_user!(
      user: @client, private_key: ROTP::Base32.random_base32,
      user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
    )
  end

  def totp_candidate(reference, operation: "first_totp_candidate")
    RpFirstMethodEnrollment.exchange(
      claims: { "operation" => operation,
                "attempt_ref" => reference,
                "cer" => @ceremony,
                "sub" => @client.public_id,
                "totp_seed" => ROTP::Base32.random_base32,
                "totp_at" => Client.database_now.to_i.div(30) * 30, },
    )
  end

  def admit_addition(reference, ceremony: @ceremony)
    RpFirstMethodEnrollment.exchange(
      claims: { "operation" => "settings_totp_admission", "attempt_ref" => reference, "cer" => ceremony },
    )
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

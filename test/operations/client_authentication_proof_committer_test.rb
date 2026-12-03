# frozen_string_literal: true

require "test_helper"

class ClientAuthenticationProofCommitterTest < ActiveSupport::TestCase
  self.fixture_table_names = []

  setup do
    [ClientStatus, ClientMfaStatus, ClientVisibility, ClientTotpCredentialStatus].each(&:ensure_defaults!)
    ClientSecurityMode.find_or_create_by!(id: ClientSecurityMode::NORMAL)
  end

  test "Step-Up TOTP revokes on failure five and refuses a later correct code" do
    now = Client.database_now
    client = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    credential = ClientTotpCredential.create_for_user!(
      user: client, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
      private_key: ROTP::Base32.random_base32,
    )
    correct_code = ROTP::TOTP.new(credential.private_key).at(now)
    wrong_code = format("%06d", (correct_code.to_i + 1) % 1_000_000)
    4.times do
      result = ClientAuthenticationProofCommitter.call!(
        claims: {
          "operation" => "step_up_totp_verify",
          "sub" => client.public_id,
          "credential_ref" => credential.public_id,
          "otp_code" => wrong_code,
          "jti" => SecureRandom.uuid,
          "exp" => now.to_i + 60,
        },
      )

      assert_equal "not_active", result.status
    end

    assert_equal 4, credential.reload.otp_attempts_count
    assert_predicate credential, :active?

    fifth_failure = ClientAuthenticationProofCommitter.call!(
      claims: {
        "operation" => "step_up_totp_verify",
        "sub" => client.public_id,
        "credential_ref" => credential.public_id,
        "otp_code" => wrong_code,
        "jti" => SecureRandom.uuid,
        "exp" => now.to_i + 60,
      },
    )

    assert_equal "not_active", fifth_failure.status
    assert_equal 5, credential.reload.otp_attempts_count
    assert_predicate credential, :revoked?

    later_correct_code = ClientAuthenticationProofCommitter.call!(
      claims: {
        "operation" => "step_up_totp_verify",
        "sub" => client.public_id,
        "credential_ref" => credential.public_id,
        "otp_code" => correct_code,
        "jti" => SecureRandom.uuid,
        "exp" => now.to_i + 60,
      },
    )

    assert_equal "not_active", later_correct_code.status
    assert_equal 5, credential.reload.otp_attempts_count
    assert_predicate credential, :revoked?
  end

  test "a persisted active TOTP already above five is revoked before a correct code" do
    now = Client.database_now
    client = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    credential = ClientTotpCredential.create!(
      user: client, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
      otp_attempts_count: 6, private_key: ROTP::Base32.random_base32,
    )
    correct_code = ROTP::TOTP.new(credential.private_key).at(now)

    result = ClientAuthenticationProofCommitter.call!(
      claims: {
        "operation" => "step_up_totp_verify",
        "sub" => client.public_id,
        "credential_ref" => credential.public_id,
        "otp_code" => correct_code,
        "jti" => SecureRandom.uuid,
        "exp" => now.to_i + 60,
      },
    )

    assert_equal "not_active", result.status
    assert_equal 5, credential.reload.otp_attempts_count
    assert_predicate credential, :revoked?
  end

  test "Secret sign-in counts failed comparisons and accepts a correct Secret after six failures" do
    previous_cutoff = ENV["APP_SECRET_SIGN_IN_REISSUE_CUTOFF"]
    now = Client.database_now
    ClientEmailStatus.ensure_defaults!
    client = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    email = "failure-budget-#{SecureRandom.hex(6)}@example.test"
    ClientEmail.create!(
      user: client, address: email, user_email_status_id: ClientEmailStatus::VERIFIED, binding_finalized_at: now,
    )
    issuance = ClientSecretIssuance.create!(
      client:, origin_operation_id: SecureRandom.uuid, origin: "manual", attempt_number: 1,
      browser_session_ref: PublicId.generate, planned_count: 1, expires_at: now + 10.minutes,
      presented_at: now, confirmed_at: now, created_at: now, updated_at: now,
    )
    secret = SecureRandom.base58(32)
    wrong_secret = (secret == "1" * 32) ? "2" * 32 : "1" * 32

    assert_not_equal secret, wrong_secret
    credential = ClientSecretCredential.create!(
      client:, issuance:, name: "Failure budget test", password: secret, confirmed_at: now, created_at: now,
    )
    ENV["APP_SECRET_SIGN_IN_REISSUE_CUTOFF"] = (now - 1.minute).iso8601
    store = Rails.configuration.x.rate_limit.fetch(:store)
    previous_backend = store.backend
    memory_store = ActiveSupport::Cache::MemoryStore.new
    store.backend = memory_store
    counter_key = "base_app:secret_authentication:client:#{client.id}"

    4.times do
      result = ClientAuthenticationProofCommitter.call!(
        claims: {
          "operation" => "secret_authentication",
          "identifier" => email,
          "secret" => wrong_secret,
          "authorization_ref" => PublicId.generate,
          "ceremony_id" => 123,
          "request_id" => SecureRandom.uuid,
          "jti" => SecureRandom.uuid,
          "exp" => now.to_i + 60,
        },
      )

      assert_equal "not_active", result.status
    end
    assert_equal 4, memory_store.read(counter_key)

    fifth_failure = ClientAuthenticationProofCommitter.call!(
      claims: {
        "operation" => "secret_authentication",
        "identifier" => email,
        "secret" => wrong_secret,
        "authorization_ref" => PublicId.generate,
        "ceremony_id" => 123,
        "request_id" => SecureRandom.uuid,
        "jti" => SecureRandom.uuid,
        "exp" => now.to_i + 60,
      },
    )

    assert_equal "not_active", fifth_failure.status
    assert_equal 5, memory_store.read(counter_key)

    sixth_failure = ClientAuthenticationProofCommitter.call!(
      claims: {
        "operation" => "secret_authentication",
        "identifier" => email,
        "secret" => wrong_secret,
        "authorization_ref" => PublicId.generate,
        "ceremony_id" => 123,
        "request_id" => SecureRandom.uuid,
        "jti" => SecureRandom.uuid,
        "exp" => now.to_i + 60,
      },
    )

    assert_equal "not_active", sixth_failure.status
    assert_equal 6, memory_store.read(counter_key)
    assert_nil credential.reload.consumed_at

    successful_secret = ClientAuthenticationProofCommitter.call!(
      claims: {
        "operation" => "secret_authentication",
        "identifier" => email,
        "secret" => secret,
        "authorization_ref" => PublicId.generate,
        "ceremony_id" => 123,
        "request_id" => SecureRandom.uuid,
        "jti" => SecureRandom.uuid,
        "exp" => now.to_i + 60,
      },
    )

    assert_equal "verified", successful_secret.status
    assert_equal client.public_id, successful_secret.client_public_id
    assert_equal 6, memory_store.read(counter_key)
    assert_predicate credential.reload.consumed_at, :present?
  ensure
    if store && previous_backend
      store.backend = previous_backend
    end
    if previous_cutoff.nil?
      ENV.delete("APP_SECRET_SIGN_IN_REISSUE_CUTOFF")
    else
      ENV["APP_SECRET_SIGN_IN_REISSUE_CUTOFF"] = previous_cutoff
    end
  end
end

# frozen_string_literal: true

require "test_helper"

class ClientRegistrationStartCommitterTest < ActiveSupport::TestCase
  test "verified email completes at H1 and refuses a replay or fresh registration for the same address" do
    ClientRegistrationCompletionMethod.find_or_create_by!(id: 1, key: "email")
    ClientRegistrationStatus::IDS.each { |id| ClientRegistrationStatus.find_or_create_by!(id:) }
    ClientEmailStatus.ensure_defaults!
    now = ClientRegistration.database_now
    claims = {
      "mth" => "email",
      "idf" => "registration-#{SecureRandom.hex(8)}@example.test",
      "bdt" => "1990-01-01",
      "exp" => now.to_i + 120,
      "jti" => SecureRandom.uuid,
      "cer" => SecureRandom.urlsafe_base64(32),
    }
    result = nil
    browser_digest = SecureRandom.hex(32)

    assert_no_difference "ClientPasskey.count" do
      assert_difference ["Client.count", "ClientEmail.count", "ClientRegistrationCompletion.count"] do
        result = ClientRegistrationStartCommitter.call!(
          claims:, browser_secret_digest: nil, new_browser_secret_digest: browser_digest,
        )
      end
    end

    assert_equal "completed", result.reason
    assert_predicate result.registration, :completed?
    assert_not_predicate result.registration, :credential_required?
    assert_predicate result.completion.client, :sign_in_allowed?

    assert_no_difference ["Client.count", "ClientEmail.count", "ClientRegistrationCompletion.count"] do
      replay = ClientRegistrationStartCommitter.call!(
        claims:, browser_secret_digest: browser_digest, new_browser_secret_digest: SecureRandom.hex(32),
      )

      assert_predicate replay, :replay?

      fresh_claims = claims.merge("jti" => SecureRandom.uuid, "cer" => SecureRandom.urlsafe_base64(32))
      duplicate = ClientRegistrationStartCommitter.call!(
        claims: fresh_claims, browser_secret_digest: nil, new_browser_secret_digest: SecureRandom.hex(32),
      )

      assert_equal "sign_in_instead", duplicate.reason
      assert_nil duplicate.registration
    end
  end

  {
    "apple" => ["https://appleid.apple.com", "app.example.registration"],
    "google" => ["https://accounts.google.com", "test.apps.googleusercontent.com"],
  }.each do |provider, (issuer, audience)|
    test "verified #{provider} identity completes without a passkey and cannot register twice" do
      method_id = ClientRegistrationCompletionMethod::IDS.fetch(provider)
      ClientRegistrationCompletionMethod.find_or_create_by!(id: method_id, key: provider)
      ClientRegistrationStatus::IDS.each { |id| ClientRegistrationStatus.find_or_create_by!(id:) }
      now = ClientRegistration.database_now.to_i
      claims = {
        "mth" => provider,
        "idf" => "test_#{SecureRandom.hex(8)}",
        "piss" => issuer,
        "paud" => audience,
        "prf" => now,
        "bdt" => "1990-01-01",
        "exp" => now + 120,
        "jti" => SecureRandom.uuid,
        "cer" => SecureRandom.urlsafe_base64(32),
      }

      assert_no_difference ["ClientPasskey.count", "ClientEmail.count"] do
        assert_difference ["Client.count", "ClientExternalIdentity.count"] do
          result = ClientRegistrationStartCommitter.call!(
            claims:, browser_secret_digest: nil, new_browser_secret_digest: SecureRandom.hex(32),
          )

          assert_equal "completed", result.reason
          assert ClientExternalIdentity.exists?(
            client: result.completion.client, provider:,
            issuer: claims.fetch("piss"), subject: claims.fetch("idf"),
          )
        end
      end

      assert_no_difference ["Client.count", "ClientExternalIdentity.count"] do
        result = ClientRegistrationStartCommitter.call!(
          claims: claims.merge("jti" => SecureRandom.uuid),
          browser_secret_digest: nil, new_browser_secret_digest: SecureRandom.hex(32),
        )

        assert_equal "sign_in_instead", result.reason
      end
    end
  end

  test "telephone remains pending for passkey proof" do
    method_id = ClientRegistrationCompletionMethod::IDS.fetch("telephone")
    ClientRegistrationCompletionMethod.find_or_create_by!(id: method_id, key: "telephone")
    ClientRegistrationStatus.find_or_create_by!(id: ClientRegistrationStatus::CREDENTIAL_PENDING)
    claims = {
      "mth" => "telephone",
      "idf" => "+8190#{SecureRandom.random_number(10**8).to_s.rjust(8, "0")}",
      "bdt" => "1990-01-01",
      "exp" => ClientRegistration.database_now.to_i + 120,
      "jti" => SecureRandom.uuid,
      "cer" => SecureRandom.urlsafe_base64(32),
    }
    result = nil

    assert_no_difference ["Client.count", "ClientTelephone.count", "ClientPasskey.count"] do
      result = ClientRegistrationStartCommitter.call!(
        claims:, browser_secret_digest: nil, new_browser_secret_digest: SecureRandom.hex(32),
      )
    end

    assert_equal "started", result.reason
    assert_predicate result.registration, :pending?
    assert_predicate result.registration, :credential_required?
  end
end

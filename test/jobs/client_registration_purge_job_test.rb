# frozen_string_literal: true

require "test_helper"

class ClientRegistrationPurgeJobTest < ActiveJob::TestCase
  test "purges only past-retention terminal registrations and expired receipts" do
    ClientRegistrationCompletionMethod.find_or_create_by!(id: 1, key: "email")
    ClientRegistrationStatus::IDS.each { |id| ClientRegistrationStatus.find_or_create_by!(id:) }
    now = ClientRegistration.database_now
    pending = registration_at(now - 9.days, expire: false)
    retained = registration_at(now - 2.days, expire: true)
    expired = registration_at(now - 9.days, expire: true)
    old_receipt = receipt(expires_at: now - 1.second)
    live_receipt = receipt(expires_at: now + 2.minutes)

    assert_no_difference "ClientRegistrationAuditOutbox.count" do
      2.times { ClientRegistrationPurgeJob.perform_now }
    end

    assert ClientRegistration.exists?(pending.id)
    assert ClientRegistration.exists?(retained.id)
    assert_not ClientRegistration.exists?(expired.id)
    assert ClientRegistrationHandoffReceipt.exists?(live_receipt.id)
    assert_not ClientRegistrationHandoffReceipt.exists?(old_receipt.id)
  end

  private

  def registration_at(now, expire:)
    ClientRegistration.transaction do
      registration =
        ClientRegistration.stub(:database_now, now) do
          ClientRegistrationTransitionWriter.start!(
            method_id: ClientRegistrationCompletionMethod::IDS.fetch("email"),
            identifier_digest: SecureRandom.hex(32), identifier: "registration@example.test",
            birthdate: Date.new(1990, 1, 1), access_ceremony_digest: SecureRandom.urlsafe_base64(32),
            browser_secret_digest: SecureRandom.hex(32),
          )
        end
      if expire
        ClientRegistration.stub(:database_now, now + 31.minutes) do
          ClientRegistrationTransitionWriter.expire!(registration)
        end
      end
      registration
    end
  end

  def receipt(expires_at:)
    ClientRegistrationHandoffReceipt.create!(
      expires_at:, jti_digest: SecureRandom.hex(32), kind: "start",
    )
  end
end

# frozen_string_literal: true

require "test_helper"

class ClientRegistrationExpiryJobTest < ActiveJob::TestCase
  test "expires only due pending registrations and writes one audit event on retry" do
    ClientRegistrationCompletionMethod.find_or_create_by!(id: 1, key: "email")
    ClientRegistrationStatus::IDS.each { |id| ClientRegistrationStatus.find_or_create_by!(id:) }
    now = ClientRegistration.database_now
    expired = start_registration(now: now - 31.minutes)
    pending = start_registration(now:)

    assert_difference -> { ClientRegistrationAuditOutbox.where(event_type: "registration.expired").count }, 1 do
      ClientRegistrationExpiryJob.perform_now
      ClientRegistrationExpiryJob.perform_now
    end

    assert_equal ClientRegistrationStatus::EXPIRED, expired.reload.status_id
    assert_predicate pending.reload, :pending?
  end

  private

  def start_registration(now:)
    ClientRegistration.stub(:database_now, now) do
      ClientRegistration.transaction do
        ClientRegistrationTransitionWriter.start!(
          method_id: ClientRegistrationCompletionMethod::IDS.fetch("email"),
          identifier_digest: SecureRandom.hex(32), identifier: "registration@example.test",
          birthdate: Date.new(1990, 1, 1), access_ceremony_digest: SecureRandom.urlsafe_base64(32),
          browser_secret_digest: SecureRandom.hex(32),
        )
      end
    end
  end
end

# typed: false
# frozen_string_literal: true

# Retention applies to the registration and replay receipt, not to the account or audit records.
class ClientRegistrationPurgeJob < ApplicationJob
  queue_as :retention
  retry_on ActiveRecord::Deadlocked

  public

  def perform(batch_size: 200)
    AppZenithRecord.connected_to(role: :writing) do
      now = ClientRegistration.database_now
      ClientRegistration.where(status_id: ClientRegistrationStatus::TERMINAL_IDS, purge_after: ..now)
        .in_batches(of: batch_size).delete_all
      ClientFirstMethodEnrollment.where.not(state: "completed").where(expires_at: ..now)
        .in_batches(of: batch_size).delete_all
      ClientRegistrationHandoffReceipt.where(expires_at: ..now).in_batches(of: batch_size).delete_all
    end
  end
end

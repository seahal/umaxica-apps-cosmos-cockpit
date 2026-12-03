# typed: false
# frozen_string_literal: true

class ClientRegistrationExpiryJob < ApplicationJob
  queue_as :retention
  retry_on ActiveRecord::Deadlocked

  public

  def perform(batch_size: 200)
    AppZenithRecord.connected_to(role: :writing) do
      pending = ClientRegistration.where(status_id: ClientRegistrationStatus::CREDENTIAL_PENDING)
      pending.where(deadline_at: ..ClientRegistration.database_now).in_batches(of: batch_size) do |batch|
        batch.pluck(:id).each { |id| expire_one(pending, id) }
      end
    end
  end

  private

  def expire_one(pending, id)
    ClientRegistration.transaction(requires_new: true) do
      registration = pending.lock("FOR UPDATE SKIP LOCKED").find_by(id:)
      if registration&.expired_at?(ClientRegistration.database_now)
        ClientRegistrationTransitionWriter.expire!(registration)
      end
    end
  rescue ActiveRecord::Deadlocked
    raise
  rescue StandardError => e
    Rails.logger.error(JitLogEvent.format("registration.expiry.failed", error_class: e.class.name))
  end
end

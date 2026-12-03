# frozen_string_literal: true

# The enrollment finalizer owns the actor lock, session authorization and Zenith receipt.
class FirstEmailCredentialWriter
  class << self
    public

    def call!(actor:, email:, operation_ref:)
      unless AppZenithRecord.lease_connection.transaction_open?
        raise ArgumentError, "First email requires a source transaction"
      end
      return unless email.is_a?(String) && email.bytesize.between?(3, 254)
      return unless IdentifierBlindIndex.normalize_email(email) == email

      ClientEmail.transaction(requires_new: true) do
        actor.client_emails.effective_binding.lock.each do |existing|
          existing.release_binding!
          ClientContactAuditOutbox.record!(
            contact_kind: "email", event_name: "released", owner_ref: actor.public_id, actor_ref: actor.public_id,
            contact_ref: existing.public_id, operation_ref:,
          )
        end
        contact = ClientEmail.create!(
          user: actor, address: email, user_email_status_id: ClientEmailStatus::VERIFIED,
          binding_finalized_at: ClientEmail.database_now,
        )
        ClientContactAuditOutbox.record!(
          contact_kind: "email", event_name: "finalized", owner_ref: actor.public_id, actor_ref: actor.public_id,
          contact_ref: contact.public_id, operation_ref:,
        )
        actor.refresh_mfa_status!
        contact
      end
    rescue ActiveRecord::RecordInvalid => e
      raise unless e.record.is_a?(ClientEmail) &&
        (e.record.errors.of_kind?(:address, :taken) || e.record.errors.of_kind?(:user_id, :taken))

      nil
    rescue ActiveRecord::RecordNotUnique => e
      index = e.cause.result.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME) if e.cause.is_a?(PG::UniqueViolation)
      raise unless %w(client_emails_effective_owner client_emails_effective_digest).include?(index)

      nil
    end
  end
end

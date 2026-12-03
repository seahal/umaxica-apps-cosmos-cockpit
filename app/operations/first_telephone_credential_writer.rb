# frozen_string_literal: true

# The enrollment finalizer owns the actor lock, session authorization and Zenith receipt.
class FirstTelephoneCredentialWriter
  class << self
    public

    def call!(actor:, telephone:, operation_ref:)
      unless AppZenithRecord.lease_connection.transaction_open?
        raise ArgumentError, "Telephone registration requires a source transaction"
      end
      return unless telephone.is_a?(String) && IdentifierBlindIndex.normalize_telephone(telephone) == telephone

      ClientTelephone.transaction(requires_new: true) do
        actor.client_telephones.effective_binding.lock.each do |existing|
          existing.release_binding!
          ClientContactAuditOutbox.record!(
            contact_kind: "telephone", event_name: "released", owner_ref: actor.public_id,
            actor_ref: actor.public_id, contact_ref: existing.public_id, operation_ref:,
          )
        end
        contact = ClientTelephone.create!(
          user: actor, number: telephone, user_identity_telephone_status_id: ClientTelephoneStatus::VERIFIED,
          binding_finalized_at: ClientTelephone.database_now,
        )
        ClientContactAuditOutbox.record!(
          contact_kind: "telephone", event_name: "finalized", owner_ref: actor.public_id, actor_ref: actor.public_id,
          contact_ref: contact.public_id, operation_ref:,
        )
        actor.refresh_mfa_status!
        contact
      end
    rescue ActiveRecord::RecordInvalid => e
      raise unless e.record.is_a?(ClientTelephone) &&
        (e.record.errors.of_kind?(:number, :taken) || e.record.errors.of_kind?(:user_id, :taken))

      nil
    rescue ActiveRecord::RecordNotUnique => e
      index = e.cause.result.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME) if e.cause.is_a?(PG::UniqueViolation)
      raise unless index.to_s.include?("telephone")

      nil
    end
  end
end

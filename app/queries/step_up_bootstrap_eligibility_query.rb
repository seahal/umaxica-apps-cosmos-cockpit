# frozen_string_literal: true

# First registration differs from recovery after loss, lockout or revocation. Base queries
# credential history at ceremony entry and rechecks it under the actor lock before committing.
class StepUpBootstrapEligibilityQuery
  class << self
    public

    def for_app_session?(actor:, session:)
      session.first_method_bootstrap_allowed?(actor:) && call(actor:)
    end

    def call(actor:)
      case actor
      when Client
        Client.connection_class_for_self.connected_to(role: :writing) do
          !ClientFirstMethodEnrollment.exists?(client_id: actor.id, state: "completed") &&
            !ClientPasskeyAuditOutbox.exists?(actor_ref: actor.public_id) &&
            !ClientContactAuditOutbox.exists?(
              owner_ref: actor.public_id, contact_kind: "email",
              event_name: %w(finalized released),
            ) &&
            !actor.client_passkeys.exists? && !actor.client_totp_credentials.exists? &&
            !actor.client_emails.where.not(
              user_email_status_id: [ClientEmailStatus::UNVERIFIED, ClientEmailStatus::UNVERIFIED_WITH_SIGN_UP,
                                     ClientEmailStatus::NOTHING,],
            ).exists?
        end
      when Operator
        Operator.connection_class_for_self.connected_to(role: :writing) do
          !actor.staff_passkeys.exists?
        end
      else
        raise ArgumentError, "bootstrap actor type unavailable"
      end
    end
  end
end

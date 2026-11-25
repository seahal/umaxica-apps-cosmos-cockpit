# frozen_string_literal: true

# Revokes the target's Governance sessions without revoking the Visa grants.
class OrgSupportRpSessionRevocation
  Denied = Class.new(StandardError)

  class << self
    public

    def active_count(target:)
      RpBaseAppRecord.connected_to(role: :writing) do
        sessions(target).where("rp_sessions.absolute_expires_at > ?", RpBaseAppRecord.database_now).count
      end
    end

    def call(actor:, target:, token:, evidence:)
      Operator.connection_class_for_self.connected_to(role: :writing) do
        actor.with_lock do
          unless SupportClientPolicy.new(target, user: actor).apply(:revoke_sessions?) &&
              StepUpEvidenceVerifier.call(actor:, token:, evidence:)
            raise Denied
          end

          revoke_sessions(target)
        end
      end
    end

    private

    def sessions(target)
      RpBaseAppSession.joins(op_session_binding: :identity_binding)
        .where(rp_identity_bindings: { subject: target.public_id, realm: "app", client_id: "base-app-ww" },
               rp_op_session_bindings: { revoked_at: nil }, revoked_at: nil,)
    end

    def revoke_sessions(target)
      RpBaseAppRecord.connected_to(role: :writing) do
        RpBaseAppRecord.transaction do
          now = RpBaseAppRecord.database_now
          candidates = sessions(target).where("rp_sessions.absolute_expires_at > ?", now)
          binding_ids = candidates.distinct.pluck(:op_session_binding_id)
          RpBaseAppOpSessionBinding.where(id: binding_ids).order(:id).lock.load
          selected = candidates.where(op_session_binding_id: binding_ids).order(:id).lock("FOR UPDATE OF rp_sessions")
          selected.to_a.each { |session| session.revoke_with_refresh_credential!(now:) }.size
        end
      end
    end
  end
end

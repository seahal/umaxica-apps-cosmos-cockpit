# frozen_string_literal: true

class BaseAppOtherSessionsRevoker
  Denied = Class.new(StandardError)

  class << self
    public

    def call(actor:, current_session:, evidence:, target_ref: nil)
      raise Denied unless current_session.is_a?(RpBaseAppSession)

      RpBaseAppRecord.connected_to(role: :writing) do
        RpBaseAppRecord.transaction do
          identity_id = RpBaseAppOpSessionBinding.find(current_session.op_session_binding_id).identity_binding_id
          sessions = RpBaseAppSession.active_for_identity(identity_id, now: RpBaseAppRecord.database_now)
          if target_ref
            target = sessions.where.not(id: current_session.id)
              .find_signed(target_ref, purpose: RpBaseAppSession::SIGN_OUT_REFERENCE_PURPOSE)
            raise ActiveRecord::RecordNotFound unless target

            sessions = sessions.where(id: [current_session.id, target.id])
          end

          binding_ids = sessions.distinct.pluck(:op_session_binding_id)
          RpBaseAppOpSessionBinding.where(id: binding_ids).order(:id).lock.load
          selected = sessions.where(op_session_binding_id: binding_ids).order(:id)
            .lock("FOR UPDATE OF rp_sessions").to_a
          if selected.none? { |session| session.id == current_session.id } ||
              !StepUpEvidenceVerifier.call(actor:, token: current_session, evidence:)
            raise Denied
          end

          now = RpBaseAppRecord.database_now
          if target && selected.none? { |session| session.id == target.id && session.absolute_expires_at > now }
            raise ActiveRecord::RecordNotFound
          end

          selected.each do |session|
            next if session.id == current_session.id || session.absolute_expires_at <= now

            session.revoke_with_refresh_credential!(now:)
          end
        end
      end
    end
  end
end

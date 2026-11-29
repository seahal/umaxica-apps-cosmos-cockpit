# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      class SessionsController < BaseController
        AUTHENTICATION_MODE = :private
        declare_authentication_mode! :private

        step_up only: %i(destroy destroy_one), scope: "session_revoke_all", at: :action

        public

        def index
          authorize!(current_client, to: :show?)
          current_session = browser_rp_access_state.rp_session
          active_sessions =
            RpBaseAppRecord.connected_to(role: :writing) do
              binding = RpBaseAppOpSessionBinding.find(current_session.op_session_binding_id)
              RpBaseAppSession.active_for_identity(binding.identity_binding_id, now: RpBaseAppRecord.database_now)
                .order(created_at: :desc, id: :desc)
                .select(:id, :created_at, :absolute_expires_at).to_a
            end
          render layout: "standalone_ceremony", locals: { active_sessions:, current_id: current_session.id }
        end

        def destroy
          revoke_sessions
        end

        def destroy_one
          revoke_sessions(target_ref: params.expect(:id))
        end

        private

        def revoke_sessions(target_ref: nil)
          authorize!(current_client, to: :update?)
          return if require_declared_step_up! == false

          BaseAppOtherSessionsRevoker.call(
            actor: current_client, current_session: browser_rp_access_state.rp_session,
            evidence: current_step_up_evidence, target_ref:,
          )
          redirect_to(base_app_identity_sessions_path(ri: params[:ri]), status: :see_other)
        rescue BaseAppOtherSessionsRevoker::Denied
          head :forbidden
        rescue ActiveRecord::RecordNotFound
          head :not_found
        end

        def step_up_navigation_targets
          location = base_app_identity_sessions_path(ri: nil)
          { return_target: location, cancel_target: location }
        end
      end
    end
  end
end

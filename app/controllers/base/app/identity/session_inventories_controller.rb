# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      class SessionInventoriesController < BaseController
        AUTHENTICATION_MODE = :private
        declare_authentication_mode! :private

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
          return if reject_step_up_for_authentication_context!

          evidence = current_step_up_evidence
          unless evidence
            return redirect_to(
              base_app_verification_path(ri: params[:ri], return_target: base_app_sessions_path(ri: nil)),
              status: :see_other,
            )
          end

          BaseAppOtherSessionsRevoker.call(
            actor: current_client, current_session: browser_rp_access_state.rp_session, evidence:, target_ref:,
          )
          redirect_to(base_app_sessions_path(ri: params[:ri]), status: :see_other)
        rescue BaseAppOtherSessionsRevoker::Denied
          head :forbidden
        rescue ActiveRecord::RecordNotFound
          head :not_found
        end
      end
    end
  end
end

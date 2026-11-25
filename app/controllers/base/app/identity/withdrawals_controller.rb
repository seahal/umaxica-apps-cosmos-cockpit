# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      class WithdrawalsController < BaseController
        AUTHENTICATION_MODE = :private
        declare_authentication_mode! :private

        layout "standalone_ceremony"

        before_action :authorize_withdrawal!
        before_action :require_preparation!, only: %i(checklist confirmation confirm cancel)
        before_action :require_withdrawal_verification!, only: %i(start confirm cancel)

        public

        def new
          if requested_flow?
            redirect_to checklist_base_app_identity_withdrawal_path(ri: params[:ri]), status: :see_other
          else
            render :new
          end
        end

        def start
          WithdrawalLifecycle.start!(**lifecycle_args)
          redirect_to checklist_base_app_identity_withdrawal_path(ri: params[:ri]), status: :see_other
        end

        def checklist
          @checks = ClientWithdrawalChecklistQuery.call(client: current_client)
          render :checklist
        end

        def confirmation
          @checks = ClientWithdrawalChecklistQuery.call(client: current_client)
          return render :checklist, status: :unprocessable_content unless @checks.values.all?

          render :confirmation
        end

        def confirm
          return head :unprocessable_content unless params[:acknowledge] == "1"

          WithdrawalLifecycle.suspend!(**lifecycle_args)
          clear_browser_rp_cookies!
          origin = Rails.configuration.x.boot_config.fetch(:hosts).exit_service
          redirect_to "#{origin}#{exit_app_root_path}", allow_other_host: true, status: :see_other
        rescue WithdrawalLifecycle::ChecklistBlocked
          @checks = ClientWithdrawalChecklistQuery.call(client: current_client)
          render :checklist, status: :unprocessable_content
        end

        def cancel
          WithdrawalLifecycle.cancel!(**lifecycle_args)
          redirect_to new_base_app_identity_withdrawal_path(ri: params[:ri]), status: :see_other
        end

        private

        def authorize_withdrawal!
          authorize!(current_client, to: :update?, with: ClientWithdrawalPolicy)
        end

        def require_preparation!
          head :not_found unless requested_flow?
        end

        def requested_flow?
          AppZenithRecord.connected_to(role: :writing) do
            current_client.client_withdrawal_flows.active.exists?(status_id: ClientWithdrawalFlowStatus::REQUESTED)
          end
        end

        def require_withdrawal_verification!
          return if current_step_up_evidence.present?

          @verification_path = base_app_verification_path(
            ri: params[:ri], return_target: new_base_app_identity_withdrawal_path(ri: nil),
          )
          render :verification, status: :unauthorized
        end

        def lifecycle_args
          { actor: current_client, current_session_public_id: current_session_public_id, request: request }
        end
      end
    end
  end
end

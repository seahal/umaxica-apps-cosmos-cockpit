# frozen_string_literal: true

module Exit
  module App
    class RecoveriesController < ApplicationController
      rescue_from Sign::WithdrawalRecoveryNotAvailableError, with: :render_exit_unavailable

      public

      def show
        available = exit_session.with_authorization { |policy, _now| policy.recover? }
        return render_exit_unavailable unless available

        render :show
      end

      def create
        WithdrawalLifecycle.recover!(actor: exit_session.client, exit_session: exit_session, request: request)
        clear_exit_cookie
        redirect_to(exit_app_completion_path, status: :see_other)
      end
    end
  end
end

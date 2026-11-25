# frozen_string_literal: true

module Exit
  module App
    class TerminationsController < ApplicationController
      rescue_from Sign::InvalidWithdrawalStateError, with: :render_exit_unavailable

      public

      def show
        available = exit_session.with_authorization { |policy, _now| policy.terminate? }
        return render_exit_unavailable unless available

        render :show
      end

      def create
        WithdrawalLifecycle.terminate!(actor: exit_session.client, exit_session: exit_session, request: request)
        clear_exit_cookie
        redirect_to(exit_app_completion_path, status: :see_other)
      end
    end
  end
end

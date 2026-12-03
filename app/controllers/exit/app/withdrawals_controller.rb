# frozen_string_literal: true

module Exit
  module App
    class WithdrawalsController < ApplicationController
      public

      def show
        content =
          exit_session.with_authorization do |policy, _now|
            confirmation = policy.confirmation
            export = ClientWithdrawalExport.find_by(
              client_withdrawal_confirmation: confirmation, client_id: exit_session.client_id,
              status: ClientWithdrawalExport::OPEN_STATUSES,
            )
            { confirmation: confirmation,
              recovery_available: policy.recover?,
              termination_available: policy.terminate?,
              export: export, }
          end
        render locals: content
      end
    end
  end
end

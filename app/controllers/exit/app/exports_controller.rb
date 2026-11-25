# frozen_string_literal: true

module Exit
  module App
    class ExportsController < ApplicationController
      public

      def show
        file = ClientWithdrawalExportOperation.download!(session: exit_session, public_id: params.expect(:public_id))

        send_data(
          file.payload, filename: "umaxica-withdrawal-export.json",
                        type: "application/json", disposition: "attachment",
        )
      end

      def create
        ClientWithdrawalExportOperation.request!(session: exit_session)
        redirect_to(exit_app_withdrawal_path, status: :see_other)
      end
    end
  end
end

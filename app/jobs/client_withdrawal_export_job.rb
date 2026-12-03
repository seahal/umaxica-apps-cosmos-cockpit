# frozen_string_literal: true

class ClientWithdrawalExportJob < ApplicationJob
  BATCH_SIZE = 100

  queue_as :retention

  public

  def perform
    AppZenithRecord.connected_to(role: :writing) do
      now = Client.database_now
      expired = ClientWithdrawalExport.joins(:client_withdrawal_confirmation)
        .where(status: ClientWithdrawalExport::OPEN_STATUSES)
        .where(client_withdrawal_confirmations: { access_deadline_at: ..now })
      generating = ClientWithdrawalExport.where(status: %w(requested generating)).where.not(id: expired.select(:id))

      expired.order(:id).limit(BATCH_SIZE).pluck(:id).each do |id|
        ClientWithdrawalExportOperation.cleanup!(export_id: id)
      end
      generating.order(:id).limit(BATCH_SIZE).pluck(:id).each do |id|
        ClientWithdrawalExportOperation.generate!(export_id: id)
      end
    end
  end
end

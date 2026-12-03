# frozen_string_literal: true

class ClientWithdrawalRpRevocationJob < ApplicationJob
  queue_as :retention
  retry_on ActiveRecord::ConnectionNotEstablished, ActiveRecord::Deadlocked, ActiveRecord::LockWaitTimeout,
           wait: :polynomially_longer

  public

  def perform(confirmation_id = nil)
    AppZenithRecord.connected_to(role: :writing) do
      confirmations = ClientWithdrawalConfirmation.joins(:client)
        .where("clients.deactivated_at = client_withdrawal_confirmations.confirmed_at")
      confirmations = confirmations.where(id: confirmation_id) if confirmation_id
      confirmations.find_each do |confirmation|
        client = Client.find(confirmation.client_id)
        client.with_lock do
          if client.deactivated_at == confirmation.confirmed_at
            ClientWithdrawalRpRevocation.call(client:)
          end
        end
      end
    end
  end
end

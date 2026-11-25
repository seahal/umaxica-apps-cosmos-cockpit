# frozen_string_literal: true

class ClientWithdrawalConfirmation < AppPrincipalRecord
  ACCESS_WINDOW_SECONDS = 744 * 60 * 60
  CAUSES = %w(self forced).freeze

  belongs_to :client
  belongs_to :client_withdrawal_flow, inverse_of: :client_withdrawal_confirmation

  validates :cause, inclusion: { in: CAUSES }
  validate :client_matches_flow

  attr_readonly :client_id, :client_withdrawal_flow_id, :cause, :confirmed_at,
                :recovery_available_at, :early_termination_available_at, :access_deadline_at

  def self.frozen_client?(client)
    client.deactivated? && exists?(client_id: client.id, confirmed_at: client.deactivated_at)
  end
  public_class_method :frozen_client?

  public

  def exit_available?(now:)
    confirmed_at <= now && now < access_deadline_at
  end

  def recovery_available?(now:)
    exit_available?(now:) && recovery_available_at <= now
  end

  def early_termination_available?(now:)
    exit_available?(now:) && early_termination_available_at <= now
  end

  private

  def client_matches_flow
    return unless client_withdrawal_flow
    return if client_id == client_withdrawal_flow.client_id

    errors.add(:client, :invalid)
  end
end

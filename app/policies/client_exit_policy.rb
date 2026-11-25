# frozen_string_literal: true

class ClientExitPolicy
  attr_reader :confirmation

  def initialize(confirmation:, now:, client: Client.find(confirmation.client_id))
    @confirmation = confirmation
    @client = client
    @now = now
  end

  public

  def login?
    return false unless @client.id == confirmation.client_id &&
      @client.deactivated_at == confirmation.confirmed_at &&
      confirmation.exit_available?(now: @now)

    ClientWithdrawalFlow.uncached do
      ClientWithdrawalFlow.exists?(
        id: confirmation.client_withdrawal_flow_id, client_id: @client.id,
        status_id: ClientWithdrawalFlowStatus::DISCARDED,
      )
    end
  end

  def status? = login?

  def request_export? = login?

  def download? = login?

  def recover?
    login? && confirmation.cause == "self" && @client.access_enabled? &&
      confirmation.recovery_available?(now: @now) &&
      !AppEnforcementCase.principal_effect_blocking?(@client.public_id, :recovery_blocked) &&
      !AppEnforcementCase.principal_effect_blocking?(@client.public_id, :reactivation_blocked)
  end

  def terminate?
    login? && confirmation.early_termination_available?(now: @now)
  end
end

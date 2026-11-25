# typed: false
# frozen_string_literal: true

class WithdrawalLifecycle
  ChecklistBlocked = Class.new(StandardError)
  RECOVERY_PERIOD = Withdrawable::WITHDRAWAL_RECOVERY_PERIOD

  class << self
    public

    def start!(actor:, current_session_public_id: nil, request: nil)
      new(actor:, current_session_public_id:, request:).start!
    end

    def cancel!(actor:, current_session_public_id: nil, request: nil)
      new(actor:, current_session_public_id:, request:).cancel!
    end

    def suspend!(actor:, current_session_public_id: nil, request: nil)
      new(actor:, current_session_public_id:, request:).suspend!
    end

    def recover!(actor:, exit_session: nil, request: nil)
      new(actor:, request:).recover!(exit_session:)
    end

    def terminate!(actor:, exit_session: nil, request: nil)
      new(actor:, request:).terminate!(exit_session:)
    end
  end

  def initialize(actor:, current_session_public_id: nil, request: nil)
    @actor = actor
    @current_session_public_id = current_session_public_id
    @request = request
  end

  public

  def start!
    with_client_lock do
      ensure_active_client!
      next if requested_flow

      now = Client.database_now
      ClientWithdrawalFlow.create!(client: actor, status_id: ClientWithdrawalFlowStatus::REQUESTED, began_at: now)
      record_after_commit!("withdrawal.requested")
    end
    actor
  end

  def cancel!
    with_client_lock do
      ensure_active_client!
      require_requested_flow!.cancel_withdrawal!(**event_attrs(now: Client.database_now, reason: "cancelled"))
      record_after_commit!("withdrawal.cancelled")
    end
    actor
  end

  def suspend!
    with_client_lock do
      if current_confirmation
        schedule_rp_revocation!(current_confirmation)
        next
      end

      ensure_active_client!
      flow = require_requested_flow!
      raise ChecklistBlocked unless ClientWithdrawalChecklistQuery.call(client: actor).values.all?

      now = Client.database_now
      timing = Umaxica::Withdrawal::TimingPolicyValue.current
      confirmation = ClientWithdrawalConfirmation.create!(
        client: actor,
        client_withdrawal_flow: flow,
        cause: "self",
        confirmed_at: now,
        recovery_available_at: now + timing.recovery_delay_seconds,
        early_termination_available_at: now + timing.early_termination_delay_seconds,
        access_deadline_at: now + ClientWithdrawalConfirmation::ACCESS_WINDOW_SECONDS,
      )
      flow.confirm_withdrawal!(**event_attrs(now:, reason: "confirmed"))
      flow.discard_withdrawal!(**event_attrs(now:, reason: "discarded"))
      actor.update!(
        withdrawal_started_at: flow.began_at,
        deactivated_at: now,
        recovery_available_at: confirmation.recovery_available_at,
        early_termination_available_at: confirmation.early_termination_available_at,
        discard_at: now,
        purge_eligible_at: confirmation.access_deadline_at,
      )
      IdentityAuthenticationStopRecorder.call(actor:, reason: "withdrawal_suspend")
      schedule_rp_revocation!(confirmation)
      record_after_commit!("withdrawal.deactivated")
    end
    actor
  end

  def recover!(exit_session:)
    with_client_lock do
      recovery_policy!(exit_session)
      # Recovery makes normal RP access possible again. Complete revocation first, including
      # when the asynchronous retry worker has yet to run.
      ClientWithdrawalRpRevocation.call(client: actor)
      policy, now = recovery_policy!(exit_session)
      confirmation = policy.confirmation
      cancel_received_privacy_requests!
      revoke_exit_access!(confirmation:, now:)
      confirmation_flow(confirmation).recover_withdrawal!(**event_attrs(now:, reason: "recovered"))
      actor.update!(
        withdrawal_started_at: nil,
        deactivated_at: nil,
        recovery_available_at: nil,
        early_termination_available_at: nil,
        discard_at: Float::INFINITY,
        purge_eligible_at: Float::INFINITY,
        withdrawn_at: nil,
      )
      record_after_commit!("withdrawal.recovered")
    end
    actor
  end

  def terminate!(exit_session:)
    with_client_lock do
      now = Client.database_now
      policy = exit_session&.authorize_locked!(client: actor, now:)
      raise Sign::InvalidWithdrawalStateError, "DISCARDED" unless policy&.terminate?
      if actor.client_retention_holds.active_at(now).exists? || enforcement_blocks_termination?
        raise Sign::InvalidWithdrawalStateError, "retention restricted"
      end

      confirmation = policy.confirmation
      revoke_exit_access!(confirmation:, now:)
      confirmation_flow(confirmation).terminate_withdrawal!(**event_attrs(now:, reason: "terminated"))
      # Complete the irreversible access transition. Existing retention handling owns erasure.
      actor.update!(withdrawn_at: now, terminated_at: now)
      IdentityAuthenticationStopRecorder.call(actor:, reason: "withdrawal_terminate")
      schedule_rp_revocation!(confirmation)
      record_after_commit!("withdrawal.terminated")
    end
    actor
  end

  private

  attr_reader :actor, :current_session_public_id, :request

  def with_client_lock(&block)
    raise Sign::InvalidWithdrawalStateError, actor.class.name unless actor.is_a?(Client)

    AppZenithRecord.connected_to(role: :writing) { actor.with_lock(&block) }
  end

  def ensure_active_client!
    return if actor.sign_in_allowed? && actor.access_enabled? && !actor.deactivated?

    raise Sign::InvalidWithdrawalStateError, "client unavailable"
  end

  def requested_flow
    actor.client_withdrawal_flows.active.find_by(status_id: ClientWithdrawalFlowStatus::REQUESTED)
  end

  def require_requested_flow!
    requested_flow || raise(Sign::InvalidWithdrawalStateError, "REQUESTED")
  end

  def current_confirmation
    return unless actor.deactivated?

    ClientWithdrawalConfirmation.find_by(client_id: actor.id, confirmed_at: actor.deactivated_at)
  end

  def confirmation_flow(confirmation)
    ClientWithdrawalFlow.find(confirmation.client_withdrawal_flow_id)
  end

  def recovery_policy!(exit_session)
    now = Client.database_now
    policy = exit_session&.authorize_locked!(client: actor, now:)
    unless policy&.recover? && actor.access_enabled? && !privacy_requests.open_for_recovery_block.exists?
      raise Sign::WithdrawalRecoveryNotAvailableError
    end

    [policy, now]
  end

  def revoke_exit_access!(confirmation:, now:)
    ClientExitSession.revoke_for_confirmation!(confirmation:, now:)
    ClientWithdrawalExportOperation.revoke_for_confirmation!(confirmation:, now:)
  end

  def enforcement_blocks_termination?
    AppEnforcementCase.principal_effect_blocking?(actor.public_id, :withdrawal_purge_blocked) ||
      AppEnforcementCase.principal_effect_blocking?(actor.public_id, :principal_hard_delete_blocked)
  end

  def privacy_requests
    actor.client_privacy_requests
  end

  def cancel_received_privacy_requests!
    privacy_requests.received.find_each do |privacy_request|
      privacy_request.cancel_from_recovery!
      record_after_commit!("privacy_erasure.cancelled", privacy_request_public_id: privacy_request.public_id)
    end
  end

  def event_attrs(now:, reason:)
    { now:, token_public_id: current_session_public_id, reason: }
  end

  def schedule_rp_revocation!(confirmation)
    Client.current_transaction.after_commit do
      ClientWithdrawalRpRevocationJob.perform_later(confirmation.id)
    end
  end

  def record_after_commit!(event_type, **context)
    Client.current_transaction.after_commit do
      WithdrawalOccurrenceRecording.record!(
        subject: actor, event_type:, request:, context: context.merge(session_public_id: current_session_public_id.to_s),
      )
    end
  end
end

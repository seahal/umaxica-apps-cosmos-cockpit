# frozen_string_literal: true

# Holds the RP authority live until the source mutation and its receipt commit together.
class ClientSecretManagementCommitOperation
  class Denied < StandardError; end

  class AlreadyCommitted < StandardError; end

  class TransactionConflict < StandardError; end

  def self.call(actor:, session:, evidence:, browser_nonce:, intent:, &mutation)
    new(actor:, session:, evidence:, browser_nonce:, intent:).call(&mutation)
  end

  public_class_method :call

  def initialize(actor:, session:, evidence:, browser_nonce:, intent:)
    @actor = actor
    @session = session
    @evidence = evidence
    @browser_nonce = browser_nonce
    @intent = intent
  end

  public

  def call
    unless @actor.is_a?(Client) && @actor.persisted? && @session.is_a?(RpBaseAppSession) &&
        @session.persisted? && @intent.is_a?(SecretManagementIntentValue) &&
        @browser_nonce.is_a?(String) && @browser_nonce.present?
      raise Denied
    end

    RpBaseAppRecord.connected_to(role: :writing) do
      AppZenithRecord.connected_to(role: :writing) do
        if RpBaseAppRecord.lease_connection.transaction_open? || AppZenithRecord.lease_connection.transaction_open?
          raise TransactionConflict, "Secret management must own its transactions"
        end

        RpBaseAppRecord.transaction do
          @actor.with_lock do
            intent_ref = authorized_intent_ref!
            raise AlreadyCommitted if ClientSecretManagementReceipt.exists?(intent_ref:)

            now = AppZenithRecord.database_now
            result = yield(now)
            ClientSecretManagementReceipt.create!(
              intent_ref:, client: @actor, **@intent.to_h, committed_at: now,
            )
            result
          end
        end
      end
    end
  end

  private

  def authorized_intent_ref!
    binding = RpBaseAppOpSessionBinding.lock.find_by(id: @session.op_session_binding_id, revoked_at: nil)
    current = RpBaseAppSession.lock.find_by(id: @session.id, public_id: @session.public_id)
    unless binding && current && current.op_session_binding_id == binding.id &&
        StepUpEvidenceVerifier.call(evidence: @evidence, actor: @actor, token: current)
      raise Denied
    end

    evidence_row = RpBaseAppSessionStepUpEvidence.lock.find_by(rp_session_id: current.id)
    state = RpStepUpState.find_by(id: evidence_row.rp_step_up_state_id) if evidence_row
    unless state && state.state_id == RpStepUpStateStatus::INSTALLED &&
        state.issuer == binding.issuer && state.client_id == binding.client_id && same_browser?(state) &&
        RpBaseAppSession.exists?(id: state.rp_session_id, op_session_binding_id: binding.id) &&
        RpSecretStepUpIntent.exists?(rp_step_up_state_id: state.id, **@intent.to_h)
      raise Denied
    end

    state.public_id
  end

  def same_browser?(state)
    digest = Digest::SHA256.hexdigest(["op-mediated-step-up", state.client_id, @browser_nonce].join("\0"))
    ActiveSupport::SecurityUtils.secure_compare(state.browser_binding_digest, digest)
  end
end

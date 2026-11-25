# frozen_string_literal: true

# Serializes settings removal with owner changes and local RP session revocation.
class BaseAppPasskeyRemoval
  class TransactionConflict < StandardError; end

  class << self
    public

    def call(actor:, session:, evidence:, public_id:)
      unless actor.is_a?(Client) && actor.persisted? && session.is_a?(RpBaseAppSession) && session.persisted?
        raise ArgumentError, "Passkey removal requires an App client and RP session"
      end

      new(actor:, session:, evidence:, public_id:).call
    end
  end

  def initialize(actor:, session:, evidence:, public_id:)
    @actor = actor
    @session = session
    @evidence = evidence
    @public_id = public_id
    @operation_ref = SecureRandom.uuid
  end

  public

  def call
    RpBaseAppRecord.connected_to(role: :writing) do
      AppZenithRecord.connected_to(role: :writing) do
        if RpBaseAppRecord.lease_connection.transaction_open? || AppZenithRecord.lease_connection.transaction_open?
          raise TransactionConflict, "Passkey removal must own its transactions"
        end

        # Open the RP transaction first so its locks survive the principal commit.
        # Acquire the Client lock first to match the login finalizer's lock order.
        RpBaseAppRecord.transaction do
          @actor.with_lock { remove_locked }
        end
      end
    end
  rescue ActiveRecord::ConnectionNotEstablished, ActiveRecord::ConnectionTimeoutError, ActiveRecord::StatementInvalid
    raise unless @removed_external_id && committed?

    :removed
  end

  private

  def remove_locked
    passkey = @actor.client_passkeys.active.lock.find_by!(public_id: @public_id)
    session = authorized_session
    return :verification_required unless session
    return :blocked unless AuthMethodGuard.can_remove_passkey?(@actor, passkey, app_session: session)

    ClientPasskeyAuditOutbox.record!(
      passkey:, event_type: "passkey.removed", surface: "app", actor_ref: @actor.public_id,
      operation_ref: @operation_ref,
    )
    passkey.destroy_for_settings!(owner: @actor)
    @removed_external_id = passkey.external_id
    :removed
  end

  def authorized_session
    binding = RpBaseAppOpSessionBinding.lock.find_by(id: @session.op_session_binding_id)
    return unless binding

    session = RpBaseAppSession.lock.find_by(id: @session.id, public_id: @session.public_id)
    return unless session && session.op_session_binding_id == binding.id

    session if StepUpEvidenceVerifier.call(evidence: @evidence, actor: @actor, token: session)
  end

  def committed?
    AppZenithRecord.connected_to(role: :writing) do
      AppZenithRecord.uncached do
        ClientPasskeyAuditOutbox.exists?(
          operation_ref: @operation_ref, event_type: "passkey.removed", surface: "app",
          actor_ref: @actor.public_id, external_id: @removed_external_id,
        ) && !ClientPasskey.exists?(user_id: @actor.id, public_id: @public_id)
      end
    end
  end
end

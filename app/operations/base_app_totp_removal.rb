# frozen_string_literal: true

# Removes one TOTP from the Base App identity pages (specs/base-app-totp-management/spec.md AC-7,
# AC-8). The Client lock serializes removal with other removals and with TOTP registration, and the
# RP session and Step-Up evidence are rechecked under it.
class BaseAppTotpRemoval
  # REVOKED is terminal under adr/app-totp-credential-lifecycle.md and holds no slot.
  REMOVABLE_STATUS_IDS = ClientTotpCredential::SLOT_CONSUMING_STATUS_IDS

  class << self
    public

    def call(actor:, session:, evidence:, public_id:)
      unless actor.is_a?(Client) && actor.persisted? && session.is_a?(RpBaseAppSession) && session.persisted?
        raise ArgumentError, "TOTP removal requires an App client and RP session"
      end

      new(actor:, session:, evidence:, public_id:).call
    end
  end

  def initialize(actor:, session:, evidence:, public_id:)
    @actor = actor
    @session = session
    @evidence = evidence
    @public_id = public_id
  end

  public

  def call
    RpBaseAppRecord.connected_to(role: :writing) do
      AppZenithRecord.connected_to(role: :writing) do
        # Open the RP transaction first and take the Client lock first, as passkey removal does.
        RpBaseAppRecord.transaction do
          @actor.with_lock { remove_locked }
        end
      end
    end
  end

  private

  def remove_locked
    totp = ClientTotpCredential.lock.find_by!(
      user_id: @actor.id, public_id: @public_id, user_identity_totp_credential_status_id: REMOVABLE_STATUS_IDS,
    )
    return :verification_required unless authorized_session?
    return :blocked unless AuthMethodGuard.can_remove_totp?(@actor, totp)
    return :blocked unless allowed_step_up_remains?(totp)

    totp.update!(user_identity_totp_credential_status_id: ClientTotpCredentialStatus::DELETED)
    :removed
  end

  def allowed_step_up_remains?(totp)
    allowed = BaseStepUpMethodPolicy.for(realm: "app", security_mode_id: @actor.security_mode_id).keys
    inventory = AuthenticationCredentialInventory.call(@actor, excluding: totp, reload: true)
    inventory.usable_step_up_capabilities.intersect?(allowed)
  end

  def authorized_session?
    binding = RpBaseAppOpSessionBinding.lock.find_by(id: @session.op_session_binding_id)
    return false unless binding

    session = RpBaseAppSession.lock.find_by(id: @session.id, public_id: @session.public_id)
    return false unless session && session.op_session_binding_id == binding.id

    StepUpEvidenceVerifier.call(evidence: @evidence, actor: @actor, token: session)
  end
end

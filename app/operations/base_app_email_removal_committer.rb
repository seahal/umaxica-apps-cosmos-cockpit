# frozen_string_literal: true

# Removes the Client's effective email from the Base App identity pages
# (specs/base-app-email-removal/spec.md). Removal releases the binding and keeps the row as retired
# history (D-1). The Client lock serializes it with replacement and other credential removals, and
# the RP session and Step-Up evidence are rechecked under it.
class BaseAppEmailRemovalCommitter
  class << self
    public

    def call(actor:, session:, evidence:, public_id:)
      unless actor.is_a?(Client) && actor.persisted? && session.is_a?(RpBaseAppSession) && session.persisted?
        raise ArgumentError, "Email removal requires an App client and RP session"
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
        # Open the RP transaction first and take the Client lock first, as passkey removal does.
        RpBaseAppRecord.transaction do
          @actor.with_lock { remove_locked }
        end
      end
    end
  rescue ActiveRecord::ConnectionNotEstablished, ActiveRecord::ConnectionTimeoutError, ActiveRecord::StatementInvalid
    raise unless @release_attempted && committed?

    :removed
  end

  private

  def remove_locked
    email = @actor.client_emails.effective_binding.lock.find_by!(public_id: @public_id)
    return :blocked if email.undeletable?
    return :verification_required unless authorized_session?
    return :blocked unless AuthMethodGuard.can_remove_email?(@actor, email)

    @release_attempted = true
    email.release_binding!
    ClientContactAuditOutbox.record!(
      contact_kind: "email", event_name: "released", owner_ref: @actor.public_id, actor_ref: @actor.public_id,
      contact_ref: email.public_id, operation_ref: @operation_ref,
    )
    @actor.refresh_mfa_status!
    :removed
  end

  def authorized_session?
    binding = RpBaseAppOpSessionBinding.lock.find_by(id: @session.op_session_binding_id)
    return false unless binding

    session = RpBaseAppSession.lock.find_by(id: @session.id, public_id: @session.public_id)
    return false unless session && session.op_session_binding_id == binding.id

    StepUpEvidenceVerifier.call(evidence: @evidence, actor: @actor, token: session)
  end

  def committed?
    AppZenithRecord.connected_to(role: :writing) do
      AppZenithRecord.uncached do
        ClientContactAuditOutbox.exists?(
          operation_ref: @operation_ref, contact_kind: "email", event_name: "released",
          owner_ref: @actor.public_id, contact_ref: @public_id,
        )
      end
    end
  end
end

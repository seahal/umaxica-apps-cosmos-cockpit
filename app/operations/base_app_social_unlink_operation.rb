# frozen_string_literal: true

class BaseAppSocialUnlinkOperation
  class TransactionConflict < StandardError; end

  def self.call(actor:, session:, evidence:, provider:)
    unless actor.is_a?(Client) && actor.persisted? &&
        session.is_a?(RpBaseAppSession) && session.persisted? &&
        ClientExternalIdentity::PROVIDERS.include?(provider)
      raise ArgumentError, "Social unlink requires an App client, RP session and supported provider"
    end

    new(actor:, session:, evidence:, provider:).call
  end
  public_class_method :call

  def initialize(actor:, session:, evidence:, provider:)
    @actor = actor
    @session = session
    @evidence = evidence
    @provider = provider
  end

  public

  def call
    RpBaseAppRecord.connected_to(role: :writing) do
      AppZenithRecord.connected_to(role: :writing) do
        if RpBaseAppRecord.lease_connection.transaction_open? || AppZenithRecord.lease_connection.transaction_open?
          raise TransactionConflict, "Social unlink must own its transactions"
        end

        # The RP transaction outlives the principal commit. The first acquired row lock belongs to the Client.
        RpBaseAppRecord.transaction do
          @actor.with_lock { unlink_locked }
        end
      end
    end
  rescue ActiveRecord::ConnectionNotEstablished, ActiveRecord::ConnectionTimeoutError, ActiveRecord::StatementInvalid
    raise unless @released_at && committed?

    :unlinked
  end

  private

  def unlink_locked
    identity = @actor.client_external_identities.effective_binding.lock.find_by(provider: @provider)
    return :verification_required unless authorized_session?
    return :no_binding unless identity
    return :blocked unless preserves_capabilities?(identity)

    ClientExternalIdentity.with_subject_lock(
      provider: @provider, issuer: identity.issuer, subject: identity.subject,
    ) do
      identity.unlink_for_settings!
      @identity_id = identity.id
      @released_at = identity.released_at
      ClientSocialAuditOutbox.record!(identity:, owner: @actor, event_name: "unlinked")
    end
    :unlinked
  end

  def preserves_capabilities?(identity)
    before = AuthenticationCredentialInventory.call(@actor, for_app_passkey_removal: true)
    after = AuthenticationCredentialInventory.call(@actor, excluding: identity, for_app_passkey_removal: true)
    # Until Access provider availability is confirmed, active social bindings may be usable.
    sign_in_required = identity.active? || before.has_usable_sign_in_capability?
    (!sign_in_required || after.has_usable_sign_in_capability?) &&
      (!before.has_usable_step_up_capability? || after.has_usable_step_up_capability?)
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
        ClientExternalIdentity.exists?(
          id: @identity_id, client_id: @actor.id, provider: @provider, state: "unlinked", released_at: @released_at,
        ) && ClientSocialAuditOutbox.exists?(
          identity_ref: @identity_id.to_s, owner_ref: @actor.public_id, provider: @provider, event_name: "unlinked",
        )
      end
    end
  end
end

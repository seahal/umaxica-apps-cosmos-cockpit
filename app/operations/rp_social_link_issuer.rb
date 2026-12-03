# frozen_string_literal: true

class RpSocialLinkIssuer
  Result = Data.define(:status, :reference, :flow_id)

  def self.call(actor:, session:, evidence:, provider:, browser_binding:)
    unless actor.is_a?(Client) && actor.persisted? && session.is_a?(RpBaseAppSession) && session.persisted? &&
        ClientExternalIdentity::PROVIDERS.include?(provider)
      raise ArgumentError, "Social link requires an App client, RP session and supported provider"
    end

    browser_digest = RpSocialLinkReferencesValue.browser_digest(browser_binding)
    new(actor:, session:, evidence:, provider:, browser_digest:).call
  end
  public_class_method :call

  def initialize(actor:, session:, evidence:, provider:, browser_digest:)
    @actor = actor
    @session = session
    @evidence = evidence
    @provider = provider
    @browser_digest = browser_digest
  end

  public

  def call
    AppZenithRecord.connected_to(role: :writing) do
      @actor.with_lock do
        RpBaseAppRecord.connected_to(role: :writing) do
          RpBaseAppRecord.transaction { issue_locked }
        end
      end
    end
  end

  private

  def issue_locked
    binding = RpBaseAppOpSessionBinding.lock.find_by(id: @session.op_session_binding_id)
    session = RpBaseAppSession.lock.find_by(
      id: @session.id, public_id: @session.public_id,
      op_session_binding_id: binding.id,
    ) if
      binding
    unless session && StepUpEvidenceVerifier.call(evidence: @evidence, actor: @actor, token: session)
      return Result.new(status: :verification_required, reference: nil, flow_id: nil)
    end

    if !@actor.sign_in_allowed? || @actor.client_external_identities.effective_binding.exists?(provider: @provider)
      return Result.new(status: :refused, reference: nil, flow_id: nil)
    end

    flow_id = PublicId.generate
    reference = RpSocialLinkReferencesValue.attempt_reference(flow_id)
    RpSocialLinkAttempt.create!(
      rp_session: session, public_id: flow_id, provider: @provider, state: "issued",
      browser_binding_digest: @browser_digest,
      attempt_ref_digest: RpSocialLinkReferencesValue.attempt_digest(reference),
      expires_at: RpBaseAppRecord.database_now + RpSocialLinkAttempt::LIFETIME,
    )
    Result.new(status: :issued, reference:, flow_id:)
  end
end

# frozen_string_literal: true

# Reserves capacity in the Base App RP while the Client lock serializes all passkey writers.
# An enrollment is authorized either by Step-Up evidence or, for a first authenticator, by bootstrap:
# the caller asks for bootstrap only when it found no evidence, and the writer credential-history
# predicate is repeated here under the Client lock (adr/base-auth-ceremony-and-seven-rp-boundary.md).
class RpPasskeyEnrollmentIssuer
  Result = Data.define(:status, :reference)

  class << self
    public

    def call(actor:, session:, evidence:, browser_binding:, bootstrap: false)
      unless actor.is_a?(Client) && actor.persisted? && session.is_a?(RpBaseAppSession) && session.persisted? &&
          browser_binding.is_a?(String) && /\A[A-Za-z0-9_-]{43}\z/.match?(browser_binding)
        raise ArgumentError, "Passkey enrollment requires a Client, App RP session and browser binding"
      end
      raise ArgumentError, "Bootstrap enrollment must not carry Step-Up evidence" if bootstrap && evidence

      new(actor:, session:, evidence:, browser_binding:, bootstrap:).call
    end
  end

  def initialize(actor:, session:, evidence:, browser_binding:, bootstrap:)
    @actor = actor
    @session = session
    @evidence = evidence
    @browser_binding = browser_binding
    @bootstrap = bootstrap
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
    binding = RpBaseAppOpSessionBinding.includes(identity_binding: :principal)
      .lock.find_by(id: @session.op_session_binding_id)
    return Result.new(status: :verification_required, reference: nil) unless binding

    session = RpBaseAppSession.lock.find_by(
      id: @session.id, public_id: @session.public_id,
      op_session_binding_id: binding.id,
    )
    unless session && authorized?(session, binding)
      return Result.new(status: :verification_required, reference: nil)
    end

    now = RpBaseAppRecord.database_now
    identity_ids = RpBaseAppIdentityBinding.where(subject: OidcSubject.accepted_for(@actor)).select(:id)
    pending = RpPasskeyEnrollment.unfinished_at(now).where(client_ref: @actor.public_id)
      .joins(:rp_session).merge(RpBaseAppSession.active_for_identity(identity_ids, now:)).count
    if @actor.client_passkeys.count + pending >= ClientPasskey::MAX_PASSKEYS_PER_USER
      return Result.new(status: :capacity_reached, reference: nil)
    end

    reference = SecureRandom.urlsafe_base64(32)
    RpPasskeyEnrollment.create!(
      rp_session: session, bootstrap: @bootstrap, public_id: PublicId.generate, client_ref: @actor.public_id,
      attempt_digest: Digest::SHA256.hexdigest(reference), browser_digest: Digest::SHA256.hexdigest(@browser_binding),
      status: "issued", expires_at: now + RpPasskeyEnrollment::LIFETIME,
    )
    Result.new(status: :issued, reference:)
  end

  def authorized?(session, binding)
    if @bootstrap
      identity = binding.identity_binding
      @actor.login_allowed? && @actor.access_enabled? && !@actor.deactivated? &&
        identity && !identity.principal.disabled_at && OidcSubject.accepted_for(@actor).include?(identity.subject) &&
        session.active?(now: RpBaseAppRecord.database_now) &&
        StepUpBootstrapEligibilityQuery.for_app_session?(actor: @actor, session:)
    else
      StepUpEvidenceVerifier.call(evidence: @evidence, actor: @actor, token: session)
    end
  end
end

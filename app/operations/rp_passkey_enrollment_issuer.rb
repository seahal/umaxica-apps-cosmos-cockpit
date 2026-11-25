# frozen_string_literal: true

# Reserves capacity in the Base App RP while the Client lock serializes all passkey writers.
class RpPasskeyEnrollmentIssuer
  Result = Data.define(:status, :reference)

  class << self
    public

    def call(actor:, session:, evidence:, browser_binding:)
      unless actor.is_a?(Client) && actor.persisted? && session.is_a?(RpBaseAppSession) && session.persisted? &&
          browser_binding.is_a?(String) && /\A[A-Za-z0-9_-]{43}\z/.match?(browser_binding)
        raise ArgumentError, "Passkey enrollment requires a Client, App RP session and browser binding"
      end

      new(actor:, session:, evidence:, browser_binding:).call
    end
  end

  def initialize(actor:, session:, evidence:, browser_binding:)
    @actor = actor
    @session = session
    @evidence = evidence
    @browser_binding = browser_binding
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
    return Result.new(status: :verification_required, reference: nil) unless binding

    session = RpBaseAppSession.lock.find_by(
      id: @session.id, public_id: @session.public_id,
      op_session_binding_id: binding.id,
    )
    unless session && StepUpEvidenceVerifier.call(evidence: @evidence, actor: @actor, token: session)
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
      rp_session: session, public_id: PublicId.generate, client_ref: @actor.public_id,
      attempt_digest: Digest::SHA256.hexdigest(reference), browser_digest: Digest::SHA256.hexdigest(@browser_binding),
      status: "issued", expires_at: now + RpPasskeyEnrollment::LIFETIME,
    )
    Result.new(status: :issued, reference:)
  end
end

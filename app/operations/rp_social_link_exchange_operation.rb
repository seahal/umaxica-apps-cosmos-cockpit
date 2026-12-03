# frozen_string_literal: true

# Processes claims verified by the App credential API. Provider facts remain candidates.
class RpSocialLinkExchangeOperation
  Result = Data.define(:status, :attributes)

  def self.call(claims:)
    new(claims:).call
  end
  public_class_method :call

  def initialize(claims:)
    @claims = claims
  end

  public

  def call
    RpBaseAppRecord.connected_to(role: :writing) do
      digest = RpSocialLinkReferencesValue.attempt_digest(@claims.fetch("attempt_ref"))
      attempt = RpSocialLinkAttempt.find_by(attempt_ref_digest: digest)
      next unless attempt

      session = RpBaseAppSession.find_by(id: attempt.rp_session_id)
      next unless session

      RpBaseAppRecord.transaction { exchange_locked(attempt, session) }
    end
  end

  private

  def exchange_locked(attempt, session)
    binding = RpBaseAppOpSessionBinding.includes(identity_binding: :principal).lock
      .find_by(id: session.op_session_binding_id)
    identity = binding&.identity_binding
    return unless identity && identity.principal.disabled_at.nil?

    session.lock!
    attempt.lock!
    now = RpBaseAppRecord.database_now
    return unless session.op_session_binding_id == binding.id && session.active?(now:) &&
      attempt.rp_session_id == session.id && @claims.fetch("exp") > now.to_i

    if attempt.expires_at <= now
      if RpSocialLinkAttempt::TRANSITIONS.key?(attempt.state)
        attempt.transition!(to: "expired", expected_version: attempt.version, reason: "deadline_elapsed")
      end
      return
    end

    subject = OidcSubject.public_id_from(identity.subject, resource_type: "client") || identity.subject
    return unless ClientAuthApiRequestVerifier::PUBLIC_ID_FORMAT.match?(subject)

    case @claims.fetch("operation")
    when "settings_social_link_admission" then admit(attempt, subject)
    when "settings_social_link_candidate" then receive(attempt, subject, now)
    else raise ArgumentError, "Unexpected social link exchange operation"
    end
  end

  def admit(attempt, subject)
    return unless attempt.state == "issued"

    attempt.transition!(to: "admitted", expected_version: attempt.version, reason: "access_admitted")
    Result.new(
      status: "admitted",
      attributes: { sub: subject,
                    provider: attempt.provider,
                    expires_at: attempt.expires_at.iso8601,
                    flow: flow(attempt), },
    )
  end

  def receive(attempt, subject, now)
    return unless @claims.fetch("sub") == subject && @claims.fetch("provider") == attempt.provider

    outcome = @claims.fetch("outcome")
    unless outcome == "verified"
      return unless attempt.state == "admitted"

      attempt.transition!(to: outcome, expected_version: attempt.version, reason: "access_#{outcome}")
      return Result.new(status: outcome, attributes: { flow: flow(attempt) })
    end

    receive_verified(attempt, now)
  end

  def receive_verified(attempt, now)
    return unless %w(admitted candidate_received).include?(attempt.state)

    identity = {
      provider: attempt.provider,
      issuer: @claims.fetch("provider_issuer"),
      subject: @claims.fetch("provider_subject"),
      audience: @claims.fetch("provider_audience"),
    }
    digest = RpSocialLinkReferencesValue.candidate_digest(**identity)
    reference = RpSocialLinkReferencesValue.result_reference(
      attempt_digest: attempt.attempt_ref_digest,
      candidate_digest: digest,
    )
    reference_digest = Digest::SHA256.digest(reference)
    if attempt.state == "candidate_received"
      candidate = RpSocialLinkCandidate.find_by(attempt_id: attempt.id)
      return unless candidate && candidate.candidate_digest == digest && candidate.result_ref_digest == reference_digest
    else
      RpSocialLinkCandidate.create!(
        attempt:, **identity.except(:provider), candidate_digest: digest, result_ref_digest: reference_digest,
        created_at: now,
      )
      attempt.transition!(to: "candidate_received", expected_version: attempt.version, reason: "candidate_verified")
    end

    Result.new(status: "candidate_received", attributes: { flow: flow(attempt), result_ref: reference })
  end

  def flow(attempt)
    { id: attempt.public_id, version: attempt.version }
  end
end

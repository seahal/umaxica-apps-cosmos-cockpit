# frozen_string_literal: true

class RpSocialLinkFinalizer
  Result = Data.define(:status, :provider)
  class TransactionConflict < StandardError; end

  def self.call(actor:, rp_session:, browser_binding:, flow_id:, flow_version:, result_ref:)
    unless actor.is_a?(Client) && actor.persisted? && rp_session.is_a?(RpBaseAppSession) && rp_session.persisted?
      raise ArgumentError, "Social link completion requires an App Client and RP session"
    end
    unless flow_id.is_a?(String) && ClientAuthApiRequestVerifier::PUBLIC_ID_FORMAT.match?(flow_id) &&
        flow_version.is_a?(Integer) && flow_version.positive?
      raise ArgumentError, "Invalid social link flow handle"
    end

    new(
      actor:, rp_session:, flow_id:, flow_version:,
      browser_digest: RpSocialLinkReferencesValue.browser_digest(browser_binding),
      result_digest: RpSocialLinkReferencesValue.attempt_digest(result_ref),
    ).call
  end
  public_class_method :call

  def initialize(actor:, rp_session:, flow_id:, flow_version:, browser_digest:, result_digest:)
    @actor = actor
    @rp_session = rp_session
    @flow_id = flow_id
    @flow_version = flow_version
    @browser_digest = browser_digest
    @result_digest = result_digest
  end

  public

  def call
    RpBaseAppRecord.connected_to(role: :writing) do
      AppZenithRecord.connected_to(role: :writing) do
        if RpBaseAppRecord.lease_connection.transaction_open? || AppZenithRecord.lease_connection.transaction_open?
          raise TransactionConflict, "Social link completion must own its transactions"
        end

        RpBaseAppRecord.transaction do
          result = @actor.with_lock { commit_locked }
          if result.status == :completed && @attempt.state == "candidate_received"
            @attempt.complete_from_receipt!(expected_version: @flow_version, receipt: @receipt)
          end
          result
        end
      end
    end
  end

  private

  def commit_locked
    return result(:refused) unless live_session?

    @attempt = RpSocialLinkAttempt.lock.find_by(public_id: @flow_id, rp_session_id: @rp_session.id)
    return result(:refused) unless @attempt &&
      ActiveSupport::SecurityUtils.secure_compare(@attempt.browser_binding_digest, @browser_digest)

    candidate = RpSocialLinkCandidate.find_by(attempt_id: @attempt.id)
    return result(:refused) unless candidate &&
      ActiveSupport::SecurityUtils.secure_compare(candidate.result_ref_digest, @result_digest)

    case @attempt.state
    when "candidate_received"
      return result(:refused) unless @attempt.version == @flow_version
    when "completed"
      return result(:refused) unless @attempt.version == @flow_version + 1
    when "expired", "refused"
      return terminal_refusal if @attempt.version == @flow_version + 1

      return result(:refused)
    else
      return result(:refused)
    end

    @receipt = matching_receipt(candidate)
    return result(:completed) if @receipt
    return result(:refused) unless @attempt.state == "candidate_received"

    if @attempt.expires_at <= RpBaseAppRecord.database_now
      @attempt.transition!(to: "expired", expected_version: @flow_version, reason: "deadline_elapsed")
      return terminal_refusal
    end

    outcome = @actor.sign_in_allowed? ? commit_binding(candidate) : result(:refused)
    return outcome unless outcome.status == :refused

    @attempt.transition!(to: "refused", expected_version: @flow_version, reason: "binding_refused")
    terminal_refusal
  end

  def live_session?
    binding = RpBaseAppOpSessionBinding.includes(identity_binding: :principal).lock
      .find_by(id: @rp_session.op_session_binding_id)
    identity = binding&.identity_binding
    return false unless identity && identity.principal.disabled_at.nil?
    return false unless [@actor.public_id, OidcSubject.for(@actor)].include?(identity.subject)

    session = RpBaseAppSession.includes(:authentication_evidence).lock.find_by(
      id: @rp_session.id, public_id: @rp_session.public_id, op_session_binding_id: binding.id,
    )
    session&.active?(now: RpBaseAppRecord.database_now) &&
      session.authentication_evidence&.authentication_context == AuthenticationContextValue::NORMAL_KEY
  end

  def matching_receipt(candidate)
    ClientSocialAuditOutbox.find_by(
      event_name: "linked", operation_ref: @attempt.public_id, owner_ref: @actor.public_id, provider: @attempt.provider,
      provider_subject_digest: subject_digest(candidate),
    )
  end

  def commit_binding(candidate)
    provider = @attempt.provider
    ClientExternalIdentity.transaction(requires_new: true) do
      ClientExternalIdentity.with_subject_lock(provider:, issuer: candidate.issuer, subject: candidate.subject) do
        next result(:refused) if binding_conflict?(candidate)

        identity = ClientExternalIdentity.create!(
          client: @actor, provider:, issuer: candidate.issuer, subject: candidate.subject, audience: candidate.audience,
          verified_at: candidate.created_at, verification_authority: "access-settings-social-link",
        )
        @receipt = ClientSocialAuditOutbox.record!(
          identity:, owner: @actor, event_name: "linked", operation_ref: @attempt.public_id,
        )
        result(:completed)
      end
    end
  rescue ActiveRecord::RecordNotUnique
    result(:refused)
  end

  def binding_conflict?(candidate)
    @actor.client_external_identities.effective_binding.exists?(provider: @attempt.provider) ||
      ClientExternalIdentity.effective_binding.exists?(issuer: candidate.issuer, subject: candidate.subject) ||
      ClientSocialAuditOutbox.exists?(
        event_name: "unlinked", provider: @attempt.provider,
        provider_subject_digest: subject_digest(candidate), released_at: @attempt.created_at..,
      )
  end

  def subject_digest(candidate)
    ClientSocialAuditOutbox.subject_digest_for(provider: @attempt.provider, subject: candidate.subject)
  end

  def result(status)
    Result.new(status:, provider: (@attempt.provider if status == :completed))
  end

  def terminal_refusal
    Result.new(status: :refused, provider: @attempt.provider)
  end
end

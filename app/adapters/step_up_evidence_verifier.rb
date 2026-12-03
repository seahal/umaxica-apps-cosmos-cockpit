# frozen_string_literal: true

# Rechecks installed Access evidence against the live RP session on the cell writer.
class StepUpEvidenceVerifier
  STEP_UP_ACR = StepUpEvidenceResolver::STEP_UP_ACR

  class << self
    public

    def call(evidence:, actor:, token:)
      new(evidence:, actor:, token:).call
    end
  end

  def initialize(evidence:, actor:, token:)
    @evidence = evidence
    @actor = actor
    @token = token
  end

  public

  def call
    record, evidence_model, actor_model = boundary
    return false unless @evidence.is_a?(StepUpEvidenceValue) && @actor.is_a?(actor_model) &&
      @actor.login_allowed? && !@actor.deactivated?

    if @actor.is_a?(Client) && !BaseStepUpMethodPolicy.allows_evidence?(
      realm: "app", security_mode_id: @actor.security_mode_id, amr: @evidence.amr,
    )
      return false
    end

    record.connected_to(role: :writing) do
      session = @token.class.includes(:authentication_evidence, op_session_binding: { identity_binding: :principal })
        .find_by(id: @token.id, public_id: @token.public_id)
      now = record.database_now
      next false unless session&.active?(now:) && @evidence.current?(now:)
      next false unless session.authentication_evidence&.authentication_context == AuthenticationContextValue::NORMAL_KEY
      next false unless matches_binding?(session)

      matches_row?(evidence_model.find_by(rp_session_id: session.id))
    end
  end

  private

  def boundary
    case @token
    when RpBaseAppSession
      [RpBaseAppRecord, RpBaseAppSessionStepUpEvidence, Client]
    when RpBaseOrgSession
      [RpBaseOrgRecord, RpBaseOrgSessionStepUpEvidence, Operator]
    else
      raise AccessOpDataUnavailableError
    end
  end

  def matches_binding?(session)
    binding = session.op_session_binding
    identity = binding&.identity_binding
    cell = session.class::CELL
    return false unless identity && identity.principal.disabled_at.nil? && binding.issuer == identity.issuer

    binding.sid == @evidence.sid && identity.subject == @evidence.sub &&
      OidcSubject.accepted_for(@actor).include?(identity.subject) &&
      binding.realm == cell.realm && identity.realm == cell.realm &&
      binding.client_id == cell.client_id && identity.client_id == cell.client_id &&
      @evidence.client_id == cell.client_id && @evidence.aud == [OidcClientRegistry.find!(cell.client_id).aud]
  end

  def matches_row?(row)
    row.present? && row.acr == STEP_UP_ACR && row.acr == @evidence.acr &&
      row.auth_time == @evidence.auth_time && row.amr == @evidence.amr &&
      row.id_token_jti_digest == @evidence.jti
  end
end

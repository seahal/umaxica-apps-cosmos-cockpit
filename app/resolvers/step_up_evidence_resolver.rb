# frozen_string_literal: true

# Builds ordinary step-up evidence from the dedicated evidence row for the authenticated Base RP session.
# Writers still recheck the evidence against their own live actor/session boundary.
class StepUpEvidenceResolver
  STEP_UP_ACR = "https://visa.umaxica.app/acr/reauthentication".freeze

  class << self
    public

    def call(access_state:, actor:, cell:)
      new(access_state:, actor:, cell:).call
    end
  end

  public

  def initialize(access_state:, actor:, cell:)
    @access_state = access_state
    @actor = actor
    @cell = cell
  end

  def call
    record_class, session_class, principal_class, expected_actor, evidence_class = boundary
    return unless valid_access_context?(expected_actor)

    return unless access_state.rp_session.is_a?(session_class)
    return unless access_state.resource.is_a?(principal_class)

    local_session_evidence(record_class:, session_class:, evidence_class:)
  end

  private

  attr_reader :access_state, :actor, :cell

  def valid_access_context?(expected_actor)
    access_state.is_a?(BrowserRpAuthentication::AccessState) && access_state.status == :valid &&
      actor.is_a?(expected_actor) && actor.login_allowed? && !actor.deactivated? && access_state.payload.is_a?(Hash)
  end

  def local_session_evidence(record_class:, session_class:, evidence_class:)
    record_class.connected_to(role: :writing) do
      session = session_class.includes(op_session_binding: { identity_binding: :principal })
        .find_by(id: access_state.rp_session.id, public_id: access_state.rp_session.public_id)
      next unless session

      verified_evidence(session:, evidence_class:, now: record_class.database_now)
    end
  end

  def boundary
    case cell
    when RpCellBinding::Cell
      case cell.connection
      when "rp_base_app"
        [RpBaseAppRecord, RpBaseAppSession, RpBaseAppPrincipal, Client, RpBaseAppSessionStepUpEvidence]
      when "rp_base_org"
        [RpBaseOrgRecord, RpBaseOrgSession, RpBaseOrgPrincipal, Operator, RpBaseOrgSessionStepUpEvidence]
      else
        raise ArgumentError, "step-up evidence is supported only by Base RP cells"
      end
    else
      raise ArgumentError, "step-up evidence requires a registered RP cell"
    end
  end

  def verified_evidence(session:, evidence_class:, now:)
    binding = session.op_session_binding
    identity = binding&.identity_binding
    return unless active_session_binding?(session:, binding:, identity:, now:)

    issuer = identity.issuer
    return unless issuer.is_a?(String) && issuer.present?

    payload = access_state.payload
    return unless token_binding_matches?(payload:, binding:, identity:, issuer:)
    return unless authentication_context_permits_step_up?(payload)

    row = evidence_class.find_by(rp_session_id: session.id)
    return unless valid_stored_evidence?(row, now:)
    if actor.is_a?(Client) && !BaseStepUpMethodPolicy.allows_evidence?(
      realm: cell.realm, security_mode_id: actor.security_mode_id, amr: row.amr,
    )
      return
    end

    StepUpEvidenceValue.new(
      acr: row.acr, amr: row.amr, auth_time: row.auth_time,
      sid: binding.sid, sub: identity.subject, client_id: identity.client_id,
      aud: payload.fetch("aud"), jti: row.id_token_jti_digest,
    )
  end

  def active_session_binding?(session:, binding:, identity:, now:)
    session.revoked_at.nil? && session.absolute_expires_at.present? && session.absolute_expires_at > now &&
      binding && identity && binding.revoked_at.nil? && identity.principal.disabled_at.nil?
  end

  def token_binding_matches?(payload:, binding:, identity:, issuer:)
    subject = payload["sub"]
    exact?(payload["iss"], issuer) && exact?(identity.issuer, issuer) &&
      identity.realm == cell.realm && identity.client_id == cell.client_id &&
      identity.principal_id == access_state.resource.id && exact?(identity.subject, subject) &&
      exact?(binding.issuer, issuer) && exact?(binding.sid, payload["sid"]) &&
      OidcSubject.accepted_for(actor).any? { |candidate| exact?(candidate, subject) } &&
      exact?(payload["client_id"], cell.client_id) && payload["aud"] == [OidcClientRegistry.find!(cell.client_id).aud]
  end

  def valid_stored_evidence?(row, now:)
    row && exact?(row.acr, STEP_UP_ACR) &&
      row.amr.is_a?(Array) && row.amr.present? &&
      row.amr.all? { |method| method.is_a?(String) && method.present? } &&
      row.auth_time.is_a?(Integer) && row.auth_time.positive? &&
      row.auth_time <= now.to_i && recent_authentication?(row.auth_time, now) &&
      row.id_token_jti_digest.is_a?(String) && row.id_token_jti_digest.match?(/\A[0-9a-f]{64}\z/)
  end

  def authentication_context_permits_step_up?(payload)
    context = payload[AuthenticationContextValue::CLAIM]
    return false unless AuthenticationContextValue::KEYS.include?(context)

    AuthenticationContextValue.for(context).step_up_permitted?
  end

  def recent_authentication?(auth_time, now)
    now.to_i < auth_time + StepUpEvidenceValue::MAX_AGE_SECONDS
  end

  def exact?(actual, expected)
    actual.is_a?(String) && expected.is_a?(String) && actual.bytesize == expected.bytesize &&
      ActiveSupport::SecurityUtils.secure_compare(actual, expected)
  end
end

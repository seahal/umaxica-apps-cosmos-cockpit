# frozen_string_literal: true

module BaseAppSecretManagement
  extend ActiveSupport::Concern

  SCOPE = "settings_secret_credential"
  INTENT_SESSION_KEY = :base_app_secret_step_up_intent

  private

  def secret_rp_session = browser_rp_access_state.rp_session

  def secret_browser_nonce = session[BaseAdmissionBrowserBinding::BROWSER_NONCE_SESSION_KEY]

  def require_secret_operation!(action, target_ref, return_target:)
    return_target = URI.parse(return_target).path
    intent = SecretManagementIntentValue.new(action:, target_ref:)
    current = secret_rp_session
    if current_step_up_evidence && RpBaseAppRecord.connected_to(role: :writing) {
      row = RpBaseAppSessionStepUpEvidence.find_by(rp_session_id: current.id)
      row && RpSecretStepUpIntent.exists?(rp_step_up_state_id: row.rp_step_up_state_id, **intent.to_h)
    }
      return true
    end

    locator = SecureRandom.urlsafe_base64(32)
    session[INTENT_SESSION_KEY] = intent.to_h.stringify_keys.merge(
      "return_target" => return_target, "session_ref" => current.public_id,
      "locator_digest" => Digest::SHA256.hexdigest(locator), "expires_at" => 5.minutes.from_now.to_i,
    )
    render_step_up_challenge!(scope: SCOPE, targets: { pt: locator })
    false
  end

  def secret_actor_context
    ActorValuesContext.empty.with(subject: current_client, actor_type: :client, tld: :app, surface: :base)
  end
end

# frozen_string_literal: true

# Access App routes serve Email, Secret and Passkey. Social middleware is installed
# conditionally in Access, so a local binding alone does not prove a usable route.
module BaseSignInMethodsValue
  METHODS = {
    ["app", SecurityModeConfigurable::NORMAL].freeze => %i(email_otp passkey secret).freeze,
    ["app", SecurityModeConfigurable::ADVANCED].freeze => [:passkey].freeze,
    ["org", SecurityModeConfigurable::ADVANCED].freeze => [:passkey].freeze,
  }.freeze
  UNAVAILABLE = [].freeze
  SOCIAL_SIGN_IN_MAX_AGE = 300.seconds

  def self.for(realm:, security_mode_id:)
    METHODS.fetch([realm, security_mode_id], UNAVAILABLE)
  end

  def self.confirmed_app_social_methods(actor:, session:, now:)
    return UNAVAILABLE unless actor.security_mode_normal? && actor.sign_in_allowed? && session.is_a?(RpBaseAppSession)

    evidence =
      RpBaseAppRecord.connected_to(role: :writing) do
        identity_ids = RpBaseAppIdentityBinding.where(subject: OidcSubject.accepted_for(actor)).select(:id)
        active_session_ids = RpBaseAppSession.active_for_identity(identity_ids, now:)
          .where(id: session.id, public_id: session.public_id).select(:id)
        RpBaseAppSessionAuthenticationEvidence.find_by(rp_session_id: active_session_ids)
      end
    return UNAVAILABLE unless evidence && evidence.auth_time <= now.to_i &&
      evidence.auth_time > now.to_i - SOCIAL_SIGN_IN_MAX_AGE.to_i

    providers = ClientExternalIdentity::PROVIDERS & evidence.amr
    actor.client_external_identities.linked.where(
      provider: providers, last_authenticated_at: (now - SOCIAL_SIGN_IN_MAX_AGE)..now,
    ).pluck(:provider).map(&:to_sym)
  end

  public_class_method :for, :confirmed_app_social_methods
end

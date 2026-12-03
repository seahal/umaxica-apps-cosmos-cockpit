# frozen_string_literal: true

module SocialLinkBrowserBinding
  BROWSER_FLOW_BINDING_KEY = :browser_flow_binding_secret

  private

  def verify_social_link_form
    return if request.get_header("HTTP_ORIGIN") == request.base_url && any_authenticity_token_valid?

    head :unprocessable_content
  end

  def social_link_browser_binding
    value = session[BROWSER_FLOW_BINDING_KEY]
    value if value.is_a?(String) && RpSocialLinkReferencesValue::FORMAT.match?(value)
  end

  def ensure_social_link_browser_binding!
    social_link_browser_binding || (session[BROWSER_FLOW_BINDING_KEY] = SecureRandom.urlsafe_base64(32))
  end
end

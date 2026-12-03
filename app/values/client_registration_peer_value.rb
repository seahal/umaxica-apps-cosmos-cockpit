# typed: false
# frozen_string_literal: true

# Origins and the Auth answer paths used by the registration handoffs
# (docs/pending-registration-routes-contract.md). The Auth answer path is Access's to confirm.
module ClientRegistrationPeerValue
  module_function

  ANSWER_PATHS = {
    "email" => "/sign/up/guard/email", "google" => "/sign/up/guard/google", "apple" => "/sign/up/guard/apple",
  }.freeze
  TOKEN_PARAMETER = "h"
  JWKS_PATH = "/.well-known/jwks.json"

  def auth_origin
    Rails.configuration.x.boot_config.fetch(:hosts).auth_service.to_s
  end

  def auth_jwks_uri
    "#{auth_origin}#{JWKS_PATH}"
  end

  def org_auth_origin
    Rails.configuration.x.boot_config.fetch(:hosts).auth_staff.to_s
  end

  def org_auth_jwks_uri
    "#{org_auth_origin}#{JWKS_PATH}"
  end

  def base_origin
    JumpRtSurface.issuer_origin("BASE_APP")
  end

  def answer_url(token, method:)
    "#{auth_origin}#{ANSWER_PATHS.fetch(method)}?#{TOKEN_PARAMETER}=#{token}"
  end
end

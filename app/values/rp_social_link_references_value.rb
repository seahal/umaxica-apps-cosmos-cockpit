# frozen_string_literal: true

module RpSocialLinkReferencesValue
  FORMAT = /\A[A-Za-z0-9_-]{43}\z/
  BROWSER_SALT = "base-app/social-link/browser/v1"
  RESULT_SALT = "base-app/social-link/result/v1"

  def self.attempt_reference(flow_id)
    unless flow_id.is_a?(String) && /\A[A-Za-z0-9_-]{21}\z/.match?(flow_id)
      raise ArgumentError, "Invalid social link flow ID"
    end

    key = Rails.application.key_generator.generate_key("base-app/social-link/attempt/v1", 32)
    Base64.urlsafe_encode64(OpenSSL::HMAC.digest("SHA256", key, flow_id), padding: false)
  end

  public_class_method :attempt_reference

  def self.attempt_digest(reference)
    unless reference.is_a?(String) && FORMAT.match?(reference)
      raise ArgumentError, "Invalid social link attempt reference"
    end

    Digest::SHA256.digest(reference)
  end

  def self.browser_digest(browser_binding)
    unless browser_binding.is_a?(String) && FORMAT.match?(browser_binding)
      raise ArgumentError, "Invalid social link browser binding"
    end

    key = Rails.application.key_generator.generate_key(BROWSER_SALT, 32)
    OpenSSL::HMAC.digest("SHA256", key, browser_binding)
  end

  def self.candidate_digest(provider:, issuer:, subject:, audience:)
    Digest::SHA256.digest(JSON.generate(provider:, issuer:, subject:, audience:))
  end

  def self.result_reference(attempt_digest:, candidate_digest:)
    unless [attempt_digest, candidate_digest].all? { |digest| digest.is_a?(String) && digest.bytesize == 32 }
      raise ArgumentError, "Invalid social link digest"
    end

    key = Rails.application.key_generator.generate_key(RESULT_SALT, 32)
    Base64.urlsafe_encode64(OpenSSL::HMAC.digest("SHA256", key, attempt_digest + candidate_digest), padding: false)
  end

  public_class_method :attempt_digest, :browser_digest, :candidate_digest, :result_reference
end

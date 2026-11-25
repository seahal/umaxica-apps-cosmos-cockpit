# typed: false
# frozen_string_literal: true

# The provider identity asserted by Auth in an authenticated, encrypted H1.
class ClientRegistrationSocialProof < Data.define(:provider, :issuer, :subject, :audience, :verified_at)
  PROFILES = {
    "google" => ["https://accounts.google.com", /\A[A-Za-z0-9_-]{1,128}\.apps\.googleusercontent\.com\z/].freeze,
    "apple" => ["https://appleid.apple.com", /\A[A-Za-z0-9][A-Za-z0-9.-]{0,254}\z/].freeze,
  }.freeze
  SUBJECT = /\A[A-Za-z0-9_.-]{1,255}\z/
  GOOGLE_SUBJECT = /\A[A-Za-z0-9_-]{1,255}\z/

  def self.from_claims(claims)
    provider, issuer, subject, audience, proved_at = claims.values_at("mth", "piss", "idf", "paud", "prf")
    profile = PROFILES[provider]
    return unless profile && issuer == profile[0]

    subject_format = (provider == "google") ? GOOGLE_SUBJECT : SUBJECT
    return unless subject.is_a?(String) && subject_format.match?(subject) &&
      audience.is_a?(String) && profile[1].match?(audience) && proved_at.is_a?(Integer) && proved_at.positive?

    new(provider:, issuer:, subject:, audience:, verified_at: Time.zone.at(proved_at))
  end

  public_class_method :from_claims
end

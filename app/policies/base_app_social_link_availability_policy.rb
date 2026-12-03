# frozen_string_literal: true

class BaseAppSocialLinkAvailabilityPolicy
  FLAGS = {
    "google" => :base_app_google_link_available,
    "apple" => :base_app_apple_link_available,
  }.freeze

  def self.available?(provider)
    FeatureFlags.enabled?(FLAGS.fetch(provider))
  end
  public_class_method :available?
end

# typed: false
# frozen_string_literal: true

module BrowserExperienceReference
  extend ActiveSupport::Concern

  class_methods do
    def active_reference(host:, reference_digest:, now: Time.current)
      where(host:, reference_digest:, state: "active").where("expires_at > ?", now)
    end
  end
end

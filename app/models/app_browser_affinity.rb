# typed: false
# frozen_string_literal: true

class AppBrowserAffinity < AppSettingRecord
  include ::BrowserExperienceReference

  validates :host, presence: true, length: { maximum: 253 }
  validates :reference_digest, presence: true, length: { is: 32 }
  validates :state, inclusion: { in: %w(active invalidated) }
  validates :expires_at, presence: true
  validates :last_sign_in_method, presence: true
end

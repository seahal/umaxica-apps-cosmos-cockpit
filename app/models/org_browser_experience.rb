# typed: false
# frozen_string_literal: true

class OrgBrowserExperience < OrgSettingRecord
  include ::BrowserExperienceReference

  validates :host, presence: true, length: { maximum: 253 }
  validates :reference_digest, presence: true, length: { is: 32 }
  validates :state, inclusion: { in: %w(active invalidated) }
  validates :expires_at, presence: true
  validates :explicit_values, exclusion: { in: [nil] }
end

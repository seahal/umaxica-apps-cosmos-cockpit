# typed: false
# frozen_string_literal: true

class OrgBrowserConsent < OrgSettingRecord
  include ::BrowserExperienceReference

  validates :host, presence: true, length: { maximum: 253 }
  validates :reference_digest, presence: true, length: { is: 32 }
  validates :state, inclusion: { in: %w(active invalidated) }
  validates :expires_at, presence: true
  validates :policy_version, :decided_at, presence: true
  validates :consented, :functional, :performant, :targetable, inclusion: { in: [true, false] }
end

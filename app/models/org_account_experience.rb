# typed: false
# frozen_string_literal: true

class OrgAccountExperience < OrgZenithRecord
  validates :actor_id, presence: true
  validates :explicit_values, exclusion: { in: [nil] }
end

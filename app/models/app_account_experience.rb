# typed: false
# frozen_string_literal: true

class AppAccountExperience < AppZenithRecord
  validates :actor_id, presence: true
  validates :explicit_values, exclusion: { in: [nil] }
end

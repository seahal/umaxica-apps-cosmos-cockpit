# typed: false
# frozen_string_literal: true

class AppAccountNotification < AppZenithRecord
  validates :actor_id, presence: true
  validates :web_push_state, inclusion: { in: %w(unset enabled disabled) }
end

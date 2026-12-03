# typed: false
# frozen_string_literal: true

module BaseSignInCompletionState
  STATES = %w(review selection activating completed cancelled expired).freeze
  TERMINAL_STATES = %w(completed cancelled expired).freeze

  public

  def terminal? = TERMINAL_STATES.include?(state)

  def live?(now: self.class.database_now)
    !terminal? && deadline_at > now
  end
end

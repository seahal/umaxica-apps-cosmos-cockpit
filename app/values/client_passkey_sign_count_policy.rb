# typed: false
# frozen_string_literal: true

# Synced passkeys (BE=true) can maintain independent counters on different devices. For other
# credentials, reject a non-increasing nonzero counter as a clone/replay signal; zero/zero remains
# valid for authenticators that do not implement counters.
module ClientPasskeySignCountPolicy
  module_function

  MAX_SIGN_COUNT = 4_294_967_295

  def accept?(backup_eligible:, stored:, observed:)
    return false unless valid_count?(stored) && valid_count?(observed)
    return true if backup_eligible
    return true if stored.zero? && observed.zero?

    observed > stored
  end

  def stored_after(backup_eligible:, stored:, observed:)
    backup_eligible ? stored : observed
  end

  def valid_count?(value)
    value.is_a?(Integer) && value.between?(0, MAX_SIGN_COUNT)
  end
  private_class_method :valid_count?
end

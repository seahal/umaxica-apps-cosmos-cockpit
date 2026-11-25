# frozen_string_literal: true

require "test_helper"

class ClientWithdrawalConfirmationTest < ActiveSupport::TestCase
  test "exit opens at confirmation and closes at the 744 hour boundary" do
    confirmed_at = Time.utc(2026, 11, 22)
    deadline = confirmed_at + (744 * 60 * 60)
    confirmation = ClientWithdrawalConfirmation.new(confirmed_at: confirmed_at, access_deadline_at: deadline)
    tick = Rational(1, 1_000_000)

    assert_not confirmation.exit_available?(now: confirmed_at - tick)
    assert confirmation.exit_available?(now: confirmed_at)
    assert confirmation.exit_available?(now: confirmed_at + tick)
    assert confirmation.exit_available?(now: deadline - tick)
    assert_not confirmation.exit_available?(now: deadline)
    assert_not confirmation.exit_available?(now: deadline + tick)
  end

  test "recovery and early termination open at their respective snapshot boundaries" do
    confirmed_at = Time.utc(2026, 11, 22)
    recovery = confirmed_at + 3600
    early_termination = confirmed_at + (7 * 24 * 3600)
    deadline = confirmed_at + (744 * 3600)
    confirmation = ClientWithdrawalConfirmation.new(
      confirmed_at: confirmed_at, recovery_available_at: recovery,
      early_termination_available_at: early_termination, access_deadline_at: deadline,
    )
    tick = Rational(1, 1_000_000)

    assert_not confirmation.recovery_available?(now: recovery - tick)
    assert confirmation.recovery_available?(now: recovery)
    assert confirmation.recovery_available?(now: recovery + tick)
    assert_not confirmation.early_termination_available?(now: early_termination - tick)
    assert confirmation.early_termination_available?(now: early_termination)
    assert confirmation.early_termination_available?(now: early_termination + tick)
    assert_not confirmation.recovery_available?(now: deadline)
    assert_not confirmation.early_termination_available?(now: deadline)
  end
end

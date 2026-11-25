# frozen_string_literal: true

require "test_helper"

class WithdrawalLifecycleSecurityTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  test "Governance recovery eligibility retains its one hour and purge deadline boundaries" do
    now = Time.utc(2026, 11, 12, 12)
    actor = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER, created_at: now - 120.days,
      withdrawal_started_at: now - 3.hours, deactivated_at: now - 2.hours,
      discard_at: now + 31.days, purge_eligible_at: now + 31.days,
    )
    available = actor.recovery_available_at
    deadline = actor.recovery_deadline

    assert_not actor.can_recover?(now: available - 1.second)
    assert actor.can_recover?(now: available)
    assert actor.can_recover?(now: available + 1.second)
    assert actor.can_recover?(now: deadline - 1.second)
    assert_not actor.can_recover?(now: deadline)
    assert_not actor.can_recover?(now: deadline + 1.second)
  end
end

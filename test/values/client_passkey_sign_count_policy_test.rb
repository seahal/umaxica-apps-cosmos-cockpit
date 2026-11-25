# frozen_string_literal: true

require "test_helper"

class ClientPasskeySignCountPolicyTest < ActiveSupport::TestCase
  self.fixture_table_names = []

  test "allows unimplemented zero counters and requires a strict increase otherwise" do
    assert ClientPasskeySignCountPolicy.accept?(backup_eligible: false, stored: 0, observed: 0)
    assert ClientPasskeySignCountPolicy.accept?(backup_eligible: false, stored: 0, observed: 1)
    assert ClientPasskeySignCountPolicy.accept?(backup_eligible: false, stored: 7, observed: 8)
    assert_not ClientPasskeySignCountPolicy.accept?(backup_eligible: false, stored: 7, observed: 7)
    assert_not ClientPasskeySignCountPolicy.accept?(backup_eligible: false, stored: 7, observed: 0)
  end

  test "does not compare or advance counters for backup eligible synced passkeys" do
    assert ClientPasskeySignCountPolicy.accept?(backup_eligible: true, stored: 9, observed: 1)
    assert_equal 9, ClientPasskeySignCountPolicy.stored_after(backup_eligible: true, stored: 9, observed: 1)
  end

  test "bounds authenticator counters to the WebAuthn unsigned long range" do
    assert_not ClientPasskeySignCountPolicy.accept?(backup_eligible: false, stored: 0, observed: -1)
    assert_not ClientPasskeySignCountPolicy.accept?(
      backup_eligible: false, stored: 0, observed: ClientPasskeySignCountPolicy::MAX_SIGN_COUNT + 1,
    )
  end
end

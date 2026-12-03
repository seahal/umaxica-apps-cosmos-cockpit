# frozen_string_literal: true

require "test_helper"

class ClientRegistrationEligibilityPolicyTest < ActiveSupport::TestCase
  self.fixture_table_names = []

  test "only a prior calendar day qualifies at the registration boundary" do
    today = Date.new(2024, 3, 1)

    assert ClientRegistrationEligibilityPolicy.birthdate_eligible?("2024-02-29", today:)

    ["2024-03-01", "2024-03-02", "", nil, "malformed"].each do |birthdate|
      assert_not ClientRegistrationEligibilityPolicy.birthdate_eligible?(birthdate, today:)
    end
  end
end

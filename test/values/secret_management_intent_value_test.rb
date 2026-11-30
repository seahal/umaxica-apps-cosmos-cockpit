# frozen_string_literal: true

require "test_helper"

class SecretManagementIntentValueTest < ActiveSupport::TestCase
  test "reservation binds a server operation locator while later actions bind a record reference" do
    locator = "f21e1e9d-1423-4612-a147-e7be6789217e"
    reference = "abCDef_ghjk-mnPqrstUv"

    assert_equal locator, SecretManagementIntentValue.new(action: "reserve", target_ref: locator).target_ref
    %w(present confirm cancel reattempt rename revoke).each do |action|
      intent = SecretManagementIntentValue.new(action:, target_ref: reference)

      assert_equal({ action:, target_ref: reference }, intent.to_h)
    end

    assert_raises(ArgumentError) { SecretManagementIntentValue.new(action: "reserve", target_ref: reference) }
    assert_raises(ArgumentError) { SecretManagementIntentValue.new(action: "rename", target_ref: locator) }
    assert_raises(ArgumentError) { SecretManagementIntentValue.new(action: "delete", target_ref: reference) }
    assert_raises(ArgumentError) { SecretManagementIntentValue.new(action: "revoke", target_ref: nil) }
  end
end

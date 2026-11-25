# frozen_string_literal: true

require "test_helper"

class BaseFapiSlotCookieValueTest < ActiveSupport::TestCase
  test "extracts one canonical handle and rejects ambiguous or malformed values" do
    handle = SecureRandom.urlsafe_base64(32)

    assert_nil BaseFapiSlotCookieValue.read("another=value")
    assert_equal handle, BaseFapiSlotCookieValue.read("another=value; __Host-rp_login_slot=#{handle}")
    assert_raises(BaseFapiSlotCookieValue::Invalid) do
      BaseFapiSlotCookieValue.read("__Host-rp_login_slot=#{handle}; __Host-rp_login_slot=#{handle}")
    end
    assert_raises(BaseFapiSlotCookieValue::Invalid) { BaseFapiSlotCookieValue.read("__Host-rp_login_slot=invalid") }
  end
end

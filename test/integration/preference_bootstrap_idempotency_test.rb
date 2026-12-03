# frozen_string_literal: true

require "test_helper"

class PreferenceBootstrapIdempotencyTest < ActionDispatch::IntegrationTest
  test "a cookieless guest page never creates Browser Experience or Consent" do
    host! "base.com.localhost"
    https!

    assert_no_difference ["ComBrowserExperience.count", "ComBrowserConsent.count"] do
      get "/guest/experience", params: { ri: "jp" }

      assert_response :success
      head "/browser/consent", params: { ri: "jp" }

      assert_response :success
    end
    assert_nil cookies["__Host-experience"]
    assert_nil cookies["__Host-consent"]
  end
end

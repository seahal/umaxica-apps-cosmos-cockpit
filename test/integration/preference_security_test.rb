# frozen_string_literal: true

require "test_helper"

class PreferenceSecurityTest < ActionDispatch::IntegrationTest
  test "unrecognized timezone cannot create or alter saved browser values" do
    host! "base.com.localhost"
    https!

    assert_no_difference "ComBrowserExperience.count" do
      patch "/guest/experience/timezone", params: { ri: "jp", value: "Mars/Base" }

      assert_response :unprocessable_content
      assert_nil response.location
    end
  end

  test "display updates never redirect to submitted return targets" do
    host! "base.com.localhost"
    https!

    ["https://example.test/path", "//example.test/path", "/other"].each do |target|
      patch "/guest/experience/theme", params: { ri: "jp", value: "dark", pt: target }

      assert_response :see_other
      location = URI.parse(response.location)

      assert_equal "base.com.localhost", location.host
      assert_equal "/guest/experience/theme/edit", location.path
      assert_not_includes location.query, "pt="
    end
  end
end

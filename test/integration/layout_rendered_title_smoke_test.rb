# typed: false
# frozen_string_literal: true

require "test_helper"

class LayoutRenderedTitleSmokeTest < ActionDispatch::IntegrationTest
  BRAND = ENV.fetch("BRAND_NAME").upcase

  test "the Base public layout renders the configured brand title" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).base_corporate.host
    get "/browser", params: { ri: "jp" }

    assert_response :success
    assert_match(/ — #{Regexp.escape(BRAND)} \(COM\)\z/, response.parsed_body.at_css("title")&.text)
  end
end

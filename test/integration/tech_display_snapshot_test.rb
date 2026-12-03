# frozen_string_literal: true

require "test_helper"

class TechDisplaySnapshotTest < ActionDispatch::IntegrationTest
  test "Tech renders a verified Org projection with explicit request overrides and no database queries" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).tech_staff.host
    https!
    values = { "region" => "us", "language" => "en", "theme" => "dark", "timezone" => "America/Denver" }
    cookies["__Secure-display-snapshot"] = DisplaySnapshotCodec.encode(values, realm: :org, now: Time.current)

    assert_no_queries { get "/", params: { ri: "jp" } }
    assert_response :success
    assert_select "html[lang=en][data-theme=dark]", count: 1

    assert_no_queries { get "/", params: { ri: "us", lx: "ja", ct: "li", tz: "etc/utc" } }
    assert_response :success
    assert_select "html[lang=ja][data-theme=light]", count: 1
  end

  test "Tech renders fallback values for an absent or invalid projection and executes no database queries" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).tech_staff.host
    https!

    assert_no_queries { get "/", params: { ri: "jp" } }
    assert_response :success
    assert_select "html[lang=ja][data-theme=system]", count: 1

    cookies["__Secure-display-snapshot"] = "invalid"
    assert_no_queries { get "/", params: { ri: "us" } }
    assert_response :success
    assert_select "html[lang=en][data-theme=system]", count: 1
  end
end

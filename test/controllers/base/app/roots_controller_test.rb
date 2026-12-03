# typed: false
# frozen_string_literal: true

require "test_helper"

# Base App has no Home page: `/` was retired by the owner (see the 2026-12-02 amendment in
# adr/home-dashboard-authentication-boundary.md). This controller serves only the Dashboard.
class Base::App::RootsControllerTest < ActionDispatch::IntegrationTest
  test "the retired Home path answers 404 on the Base App host" do
    host! ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    get "/", params: { ri: "jp" }

    assert_response :not_found
  end

  test "anonymous Dashboard is sent to the neutral sign entry" do
    host! ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    get base_app_dashboard_url(ri: "jp")

    assert_response :see_other
    location = URI.parse(response.location)

    assert_equal "/sign", location.path
    assert_equal({ "ri" => "jp", "target_link_uri" => "/dashboard" }, Rack::Utils.parse_query(location.query))
    assert_equal "no-store", response.headers["Cache-Control"]
  end
end

# typed: false
# frozen_string_literal: true

require "test_helper"

# Base Org has no Home page: `/` was retired by the owner (see the 2026-12-02 amendment in
# adr/home-dashboard-authentication-boundary.md). This controller serves only the Dashboard.
class Base::Org::RootsControllerTest < ActionDispatch::IntegrationTest
  test "the retired Home path answers 404 on the Base Org host" do
    host! ENV.fetch("PUBLIC_BASE_STAFF_URL")
    get "/", params: { ri: "jp" }

    assert_response :not_found
  end

  test "anonymous Dashboard redirects to the Base Org sign entry with a local return target" do
    host! ENV.fetch("PUBLIC_BASE_STAFF_URL")
    get base_org_dashboard_url(ri: "jp")

    assert_response :see_other
    assert_equal "/sign", URI.parse(response.location).path
    query = Rack::Utils.parse_nested_query(URI.parse(response.location).query.to_s)

    assert_equal "jp", query.fetch("ri")
    assert_equal "/dashboard", query.fetch("target_link_uri")
    assert_equal "no-store", response.headers["Cache-Control"]
  end
end

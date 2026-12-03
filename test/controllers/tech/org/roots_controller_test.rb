# typed: false
# frozen_string_literal: true

require "test_helper"

class Tech::Org::RootsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @host = ENV.fetch("PUBLIC_TECH_STAFF_URL")
    host! @host
  end

  test "the public landing page has no retired sign-in entry" do
    get tech_org_root_path(ri: "jp")

    assert_response :success
    page = JSON.parse(css_select("script[data-page='app']").sole.text)

    assert_equal "tech/org/roots/index", page.fetch("component")
    assert_equal I18n.t("tech.org.roots.heading"), page.dig("props", "heading")
    assert_nil page.dig("props", "chrome", "account_navigation")
    assert_select 'a[href="/sign"]', count: 0
  end
end

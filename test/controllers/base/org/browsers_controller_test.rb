# typed: false
# frozen_string_literal: true

require "test_helper"

# `/browser` is the anonymous-reachable Base Org page now that `/` is retired, so the open-page
# contracts that Home used to carry are asserted here.
class Base::Org::BrowsersControllerTest < ActionDispatch::IntegrationTest
  setup do
    host! ENV.fetch("PUBLIC_BASE_STAFF_URL")
  end

  test "renders the anonymous browser settings page with the local RP sign entry" do
    get base_org_browser_url(ri: "jp")

    assert_response :success
    assert_equal "base/org/experience/settings", inertia_component
    navigation = inertia_props.dig("chrome", "account_navigation")

    assert_not navigation.fetch("signed_in")
    assert_equal I18n.t("layouts.shared.account_navigation.sign_up_or_in"),
                 navigation.fetch("links").sole.fetch("label")
    assert_equal "/sign?ri=jp", navigation.fetch("links").sole.fetch("href")
  end

  test "a malformed RP credential is detached before the page renders anonymously" do
    access_cookie = OidcRpBrowserCredentialContract::ACCESS_COOKIE
    session_cookie = OidcRpBrowserCredentialContract::SESSION_COOKIE
    cookies[access_cookie] = "malformed-access-credential"
    cookies[session_cookie] = "stale-local-session"

    get base_org_browser_url(ri: "jp")

    assert_response :success
    set_cookie_header = Array(response.headers["Set-Cookie"]).join("\n")
    [access_cookie, session_cookie].each do |cookie_name|
      deletion = set_cookie_header.lines.find { |line| line.start_with?("#{cookie_name}=") }

      assert_predicate deletion, :present?, "expected #{cookie_name} to be detached"
    end
  end

  test "an unknown region is canonicalized to the default on the same path" do
    get base_org_browser_url(ri: "xx")

    assert_response :found
    assert_redirected_to base_org_browser_url(ri: "jp")
  end

  test "a missing region is canonicalized to the default on the same path" do
    get "/browser"

    assert_response :found
    assert_redirected_to base_org_browser_url(ri: "jp")
  end

  test "a supported non-default region and extra request context stay on the page" do
    get base_org_browser_url(ri: "us", ct: "dr", lx: "en", tz: "asia/tokyo")

    assert_response :success
    assert_nil response.location
  end
end

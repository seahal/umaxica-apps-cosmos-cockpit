# typed: false
# frozen_string_literal: true

require "test_helper"

# `/browser` is the anonymous-reachable Base App page now that `/` is retired, so the open-page
# contracts that Home used to carry (request id, region canonicalization, refused-credential
# detachment) are asserted here.
class Base::App::BrowsersControllerTest < ActionDispatch::IntegrationTest
  setup do
    host! ENV.fetch("PUBLIC_BASE_SERVICE_URL")
  end

  test "renders the anonymous browser settings page with the local RP sign entry" do
    get base_app_browser_url(ri: "jp")

    assert_response :success
    assert_equal "base/app/experience/settings", inertia_component
    assert_equal "no-store", response.headers.fetch("Cache-Control")
    navigation = inertia_props.dig("chrome", "account_navigation")

    assert_not navigation.fetch("signed_in")
    assert_equal "/sign?ri=jp", navigation.fetch("links").sole.fetch("href")
  end

  test "a malformed RP credential is detached before the page renders anonymously" do
    access_cookie = OidcRpBrowserCredentialContract::ACCESS_COOKIE
    session_cookie = OidcRpBrowserCredentialContract::SESSION_COOKIE
    cookies[access_cookie] = "malformed-access-credential"
    cookies[session_cookie] = "stale-local-session"

    get base_app_browser_url(ri: "jp")

    assert_response :success
    assert_not inertia_props.dig("chrome", "account_navigation").fetch("signed_in")
    set_cookie_header = Array(response.headers["Set-Cookie"]).join("\n")
    [access_cookie, session_cookie].each do |cookie_name|
      deletion = set_cookie_header.lines.find { |line| line.start_with?("#{cookie_name}=") }

      assert_predicate deletion, :present?, "expected #{cookie_name} to be detached"
      assert_match(/(?:max-age=0|expires=Thu, 01 Jan 1970)/i, deletion)
    end
  end

  test "preserves an incoming request id through Rails request and response handling" do
    request_id = "550e8400-e29b-41d4-a716-446655440000"

    get base_app_browser_url(ri: "jp"), headers: { "X-Request-ID" => request_id }

    assert_response :success
    assert_equal request_id, response.headers.fetch("X-Request-Id")
  end

  test "generates a request id when the request does not provide one" do
    get base_app_browser_url(ri: "jp")

    assert_response :success
    assert_predicate response.headers.fetch("X-Request-Id"), :present?
  end

  test "an unknown region is canonicalized to the default on the same path" do
    get base_app_browser_url(ri: "xx")

    assert_response :found
    assert_redirected_to base_app_browser_url(ri: "jp")
  end

  test "a missing region is canonicalized to the default on the same path" do
    get "/browser"

    assert_response :found
    assert_redirected_to base_app_browser_url(ri: "jp")
  end

  test "a supported non-default region and extra request context stay on the page" do
    get base_app_browser_url(ri: "us", ct: "dr", lx: "en", tz: "asia/tokyo")

    assert_response :success
    assert_nil response.location
  end
end

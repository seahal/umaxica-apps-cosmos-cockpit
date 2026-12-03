# typed: false
# frozen_string_literal: true

require "test_helper"

# `/browser` is the anonymous Base Com entry now that `/` is retired. Base Com is anonymous only:
# it has no Home, Dashboard or sign entry, and it reads only corporate settings and chronicle data.
class Base::Com::BrowsersControllerTest < ActionDispatch::IntegrationTest
  setup do
    host! ENV.fetch("PUBLIC_BASE_CORPORATE_URL")
  end

  test "renders the anonymous browser settings page" do
    get base_com_browser_url(ri: "jp")

    assert_response :success
    assert_equal "base/com/experience/settings", inertia_component
    assert_equal "no-store", response.headers.fetch("Cache-Control")
  end

  test "anonymous browser and Experience screens read only corporate settings and chronicle databases" do
    assert_corporate_database_access do
      get(base_com_browser_path(ri: "jp"))

      assert_response :success
      get(base_com_guest_experience_path(ri: "jp"))

      assert_response :success
      get(edit_base_com_guest_experience_theme_path(ri: "jp"))

      assert_response :success
    end
  end

  test "an unknown region is canonicalized to the default on the same path" do
    get base_com_browser_url(ri: "xx")

    assert_response :found
    assert_redirected_to base_com_browser_url(ri: "jp")
  end

  test "a missing region is canonicalized to the default on the same path" do
    get "/browser"

    assert_response :found
    assert_redirected_to base_com_browser_url(ri: "jp")
  end

  test "extra request context stays on the anonymous page" do
    get base_com_browser_url(ri: "jp", ct: "dr", lx: "en", tz: "asia/tokyo")

    assert_response :success
    assert_nil response.location
  end

  test "an injected RP credential cookie does not change the anonymous result" do
    headers = {
      "Cookie" => [
        "#{OidcRpBrowserCredentialContract::ACCESS_COOKIE}=injected-access-token",
        "#{OidcRpBrowserCredentialContract::REFRESH_COOKIE}=injected-refresh-token",
      ].join("; "),
    }

    get base_com_browser_url(ri: "jp"), headers: headers

    assert_response :success
    assert_equal "base/com/experience/settings", inertia_component
    assert_nil inertia_props.dig("chrome", "account_navigation")
  end

  test "the retired Home and the removed signed-in Dashboard and sign entry answer 404" do
    %w(/ /dashboard /sign).each do |path|
      get path, params: { ri: "jp" }

      assert_response :not_found, path
    end
  end

  private

  def assert_corporate_database_access
    databases = []
    subscriber =
      ActiveSupport::Notifications.subscribe("sql.active_record") do |_name, _start, _finish, _id, payload|
        connection = payload[:connection]
        databases << connection.pool.db_config.name if connection
      end

    yield

    assert_empty databases.uniq - %w(com_setting com_setting_replica chronicle chronicle_replica)
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
  end
end

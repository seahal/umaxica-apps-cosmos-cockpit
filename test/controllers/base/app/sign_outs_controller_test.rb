# frozen_string_literal: true

require "test_helper"

class Base::App::SignOutsControllerTest < ActionDispatch::IntegrationTest
  fixtures :clients

  setup do
    @host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! @host
    https!
    @client = clients(:one)
    @headers = as_user_headers(@client, host: @host, select_available_app_persona: false)
    session_id = Rack::Utils.parse_cookies_header(@headers.fetch("Cookie")).fetch(
      OidcRpBrowserCredentialContract::SESSION_COOKIE,
    )
    @rp_session = RpBaseAppSession.includes(:op_session_binding).find_by!(public_id: session_id)
    access_token = jwt_access_token_for(@client, host: @host)
    @headers["Cookie"] = [
      @headers.fetch("Cookie"),
      "#{OidcRpBrowserCredentialContract::ACCESS_COOKIE}=#{Rack::Utils.escape(access_token)}",
    ].join("; ")
    @headers["HTTP_COOKIE"] = @headers.fetch("Cookie")
  end

  test "Base App exposes only its sign out confirmation, completion and logout receiver paths" do
    routes =
      Rails.application.routes.routes.filter_map do |route|
        next unless route.defaults[:controller].to_s.start_with?("base/app/sign_outs", "base/app/oidc/closures")

        [route.verb, route.path.spec.to_s, route.defaults[:controller], route.defaults[:action]]
      end

    assert_includes routes, ["GET", "/sign/out(.:format)", "base/app/sign_outs", "show"]
    assert_includes routes, ["POST", "/sign/out(.:format)", "base/app/sign_outs", "create"]
    assert_includes routes, ["GET", "/sign/out/completion(.:format)", "base/app/sign_outs", "show"]
    assert_includes routes, ["POST", "/oidc/closures(.:format)", "base/app/oidc/closures", "create"]
  end

  test "the authenticated Base App header targets the sign out POST" do
    get base_app_welcome_url(ri: "jp", host: @host), headers: @headers

    assert_response :success
    navigation = inertia_props.dig("chrome", "account_navigation")

    assert navigation.fetch("signed_in")
    assert_equal I18n.t("layouts.shared.account_navigation.label"), navigation.fetch("label")
    assert_equal(
      [{ "label" => I18n.t("layouts.shared.account_navigation.sign_out"), "href" => "/sign/out?ri=jp" }],
      navigation.fetch("links"),
    )
  end

  test "removed RP sign-out confirmation paths are not routable" do
    %w(/sign/out/new /sign/out/edit).each do |path|
      assert_raises(ActionController::RoutingError) do
        Rails.application.routes.recognize_path("https://#{@host}#{path}", method: :get)
      end
    end

    assert_nil @rp_session.reload.revoked_at
  end

  test "POST sign out without the Rails CSRF token is refused without revoking the RP session" do
    original = Base::App::SignOutsController.allow_forgery_protection
    Base::App::SignOutsController.allow_forgery_protection = true

    post(
      base_app_sign_out_url(host: @host, ri: "jp"), params: { ri: "jp" }, headers: @headers.merge(
        "Origin" => "https://#{@host}", "Sec-Fetch-Site" => "same-origin",
      ),
    )

    assert_response :unprocessable_content
    assert_nil @rp_session.reload.revoked_at
    assert_nil response.location
  ensure
    Base::App::SignOutsController.allow_forgery_protection = original
  end

  test "sign out requires the current local RP session" do
    post base_app_sign_out_url(host: @host, ri: "jp"), headers: host_headers(@host)

    assert_response :unauthorized
    assert_nil response.location
    assert_nil @rp_session.reload.revoked_at
  end

  test "unavailable Visa discovery returns a plain 503 after local logout commits" do
    unavailable = ->(**) { raise Oidc::AcmeServiceOrigin::ConfigurationUnavailable }

    OidcOpDiscoveryClient.stub(:endpoint, unavailable) do
      post base_app_sign_out_url(host: @host, ri: "jp"), headers: @headers
    end

    assert_response :service_unavailable
    assert_equal "text/plain", response.media_type
    assert_equal I18n.t("oidc_rp.retry_later", locale: :ja), response.body
    assert_predicate @rp_session.reload.revoked_at, :present?
    assert_equal '"cache", "storage"', response.headers["Clear-Site-Data"]
    assert_nil response.location
  end

  test "RP sign out commits locally, sends Visa a direct no-hint request, and consumes completion once" do
    original = Base::App::SignOutsController.allow_forgery_protection
    Base::App::SignOutsController.allow_forgery_protection = true
    welcome_forgery_protection = Base::App::WelcomesController.allow_forgery_protection
    Base::App::WelcomesController.allow_forgery_protection = true
    get(base_app_welcome_url(host: @host, ri: "jp"), headers: @headers)

    assert_response :success
    csrf_token = css_select("meta[name='csrf-token']").sole["content"]
    bound_refresh_token = [
      @rp_session.op_session_binding.sid, "test-refresh-token",
    ].join(".")
    @headers["Cookie"] = [
      @headers.fetch("Cookie"),
      "#{OidcRpBrowserCredentialContract::REFRESH_COOKIE}=#{Rack::Utils.escape(bound_refresh_token)}",
      "__Secure-display-snapshot=previous-projection",
    ].join("; ")
    @headers["HTTP_COOKIE"] = @headers["Cookie"]
    @headers.fetch("Cookie").split("; ").each do |pair|
      name, value = pair.split("=", 2)
      cookies[name] = Rack::Utils.unescape(value.to_s)
    end
    browser_headers = @headers.except("Cookie", "HTTP_COOKIE")
    revoked_token = nil
    visa_origin = Oidc::AcmeServiceOrigin.from_configured_host(
      Rails.configuration.x.boot_config.fetch(:hosts).visa_service.host, default_scheme: "https",
    )

    OidcOpRevocationClient.stub(
      :revoke, ->(token:, client_id:, origin:) {
                 assert_equal RpBaseAppSession::CLIENT_ID, client_id
                 assert_equal visa_origin, origin
                 revoked_token = token
                 OidcOpRevocationClient::Result.new(outcome: :success)
               },
    ) do
      JumpRtIssuer.stub(:call, ->(**) { flunk("App logout must go directly to Visa") }) do
        post(
          base_app_sign_out_url(host: @host, ri: "jp"), params: { ri: "jp" }, headers: browser_headers.merge(
            "Origin" => request.base_url, "Sec-Fetch-Site" => "same-origin", "X-CSRF-Token" => csrf_token,
          ),
        )
      end
    end

    assert_response :see_other
    assert_predicate @rp_session.reload.revoked_at, :present?
    uri = URI.parse(response.location)
    query = Rack::Utils.parse_nested_query(uri.query.to_s)

    assert_equal visa_origin.host, uri.host
    assert_equal "/oidc/logout", uri.path
    assert_equal %w(client_id post_logout_redirect_uri state), query.keys.sort
    assert_equal "base-app-ww", query.fetch("client_id")
    assert_equal "/sign/out/completion", URI.parse(query.fetch("post_logout_redirect_uri")).path
    assert_equal "jp", Rack::Utils.parse_nested_query(URI.parse(query.fetch("post_logout_redirect_uri")).query).fetch("ri")
    assert_predicate query.fetch("state"), :present?
    assert_not query.key?("id_token_hint")

    cookie_names = set_cookie_names

    [OidcRpBrowserCredentialContract::ACCESS_COOKIE, OidcRpBrowserCredentialContract::REFRESH_COOKIE,
     OidcRpBrowserCredentialContract::SESSION_COOKIE,].each do |cookie_name|
      assert_includes cookie_names, cookie_name
    end
    assert_includes response.headers["Set-Cookie"].to_s, "__Secure-display-snapshot=;"
    assert_equal revoked_token, bound_refresh_token, "only the matching Refresh Token is revoked"

    get(
      base_app_sign_out_completion_url(host: @host, ri: "jp", state: query.fetch("state")),
      headers: host_headers(@host),
    )

    assert_response :success
    assert_select "h1", I18n.t("sign.shared.sign_out.completed_title")
    assert_select "form", false
    assert_select "a[href=?]", base_app_sign_show_path(ri: "jp"),
                  text: I18n.t("layouts.shared.account_navigation.sign_up_or_in"), count: 1
    assert_equal '"cache", "storage"', response.headers["Clear-Site-Data"]
    assert_nil session[SignOutNotice::SIGN_OUT_NOTICE_SESSION_KEY]

    get(
      base_app_sign_out_completion_url(host: @host, ri: "jp", state: query.fetch("state")),
      headers: host_headers(@host),
    )

    assert_response :not_found
  ensure
    Base::App::WelcomesController.allow_forgery_protection = welcome_forgery_protection
    Base::App::SignOutsController.allow_forgery_protection = original
  end
end

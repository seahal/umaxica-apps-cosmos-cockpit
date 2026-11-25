# frozen_string_literal: true

require "test_helper"

class BaseVisaLogoutReturnTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  setup do
    [ClientStatus, ClientMfaStatus, ClientVisibility,
     OperatorStatus, OperatorMfaStatus, OperatorVisibility,].each(&:ensure_defaults!)
    ClientSecurityMode.find_or_create_by!(id: ClientSecurityMode::NORMAL)
    OperatorSecurityMode.find_or_create_by!(id: OperatorSecurityMode::ADVANCED)
    OperatorPasskeyStatus.find_or_create_by!(id: OperatorPasskeyStatus::ACTIVE)
    @app_users =
      2.times.map do
        Client.create!(
          security_mode_id: ClientSecurityMode::NORMAL,
          status_id: ClientStatus::ACTIVE,
          visibility_id: ClientVisibility::USER,
        )
      end
    @org_staff =
      2.times.map do
        Operator.create!(
          security_mode_id: OperatorSecurityMode::ADVANCED,
          status_id: OperatorStatus::ACTIVE,
          visibility_id: OperatorVisibility::STAFF,
        )
      end
    @org_staff.each { |operator| OperatorPasskeyTestSupport.give_two_active_passkeys!(operator) }
  end

  %i(app org).product(
    [%w(cancelled original), %w(stopped newer), %w(stopped original)],
  ).each do |realm, (outcome, browser_session)|
    test "#{realm} handles a verified Visa #{outcome} result with the #{browser_session} browser session" do
      host = ENV.fetch((realm == :app) ? "PUBLIC_BASE_SERVICE_URL" : "PUBLIC_BASE_STAFF_URL")
      host! host
      https!
      headers, model =
        if realm == :app
          [as_user_headers(@app_users.fetch(0), host:, select_available_app_persona: false), RpBaseAppSession]
        else
          [as_staff_headers(@org_staff.fetch(0), host:), RpBaseOrgSession]
        end
      cookie_name = OidcRpBrowserCredentialContract::SESSION_COOKIE
      session_id = Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).fetch(cookie_name)
      original = model.find_by!(public_id: session_id)
      original.update!(logout_id_token_hint: "fixture-verified-id-token")
      cookies[cookie_name] = session_id
      browser_headers = headers.except("Cookie", "HTTP_COOKIE")
      logout_url = nil
      jump =
        ->(namespace:, url:, dst:, preserve_query_keys:) {
          logout_url = url
          "opaque-ticket"
        }
      gateway = RedirectsTargetResult.ok(kind: :external, source: :test, value: "https://jump.example.test/redirect")
      hosts = Rails.configuration.x.boot_config.fetch(:hosts)
      visa_host = (realm == :app) ? hosts.visa_service.host : hosts.visa_staff.host
      JumpRtIssuer.stub(:call, jump) do
        RedirectsJumpGatewayUrl.stub(:call, gateway) do
          OidcOpDiscoveryClient.stub(:endpoint, "https://#{visa_host}/oidc/logout") do
            post "/sign/out?ri=jp", headers: browser_headers.merge("Referer" => "https://#{host}/dashboard")
          end
        end
      end

      assert_response :see_other
      assert_predicate original.reload, :active?
      if realm == :app
        assert_nil logout_url
        logout_url = response.location

        assert_equal "https", URI.parse(logout_url).scheme
        assert_equal visa_host, URI.parse(logout_url).host
        assert_equal "/oidc/logout", URI.parse(logout_url).path
        assert_not_includes set_cookie_names, cookie_name
      else
        assert_equal "https://jump.example.test/redirect", response.location
      end
      fields = Rack::Utils.parse_nested_query(URI.parse(logout_url).query)

      assert_equal "fixture-verified-id-token", fields.fetch("id_token_hint")
      visa = BaseFapiVisaClient.new(
        origin: Oidc::AcmeServiceOrigin.from("https://visa.example.test", default_scheme: "https"), realm:,
      )
      replacement = replacement_session(realm, host, cookie_name) if browser_session == "newer"
      cookies[OidcRpBrowserCredentialContract::ACCESS_COOKIE] = "fixture-access-credential"
      cookies[OidcRpBrowserCredentialContract::REFRESH_COOKIE] = "fixture-refresh-credential"
      decision = BaseFapiVisaClient::LogoutStatus.new(active: outcome == "cancelled", outcome:)
      if outcome == "cancelled"
        original.update!(visa_status_valid_until: original.class.database_now)
        unavailable = ->(**) { raise BaseFapiVisaClient::ExchangeFailed, "Visa unavailable" }
        visa.stub(:logout_status, unavailable) do
          BaseFapiVisaClient.stub(:new, visa) do
            get "/sign/out/completion", params: { ri: "jp", state: fields.fetch("state") }, headers: browser_headers
          end
        end

        assert_response :service_unavailable
        assert_select "a[href^='/sign/out/completion?']", count: 1
        assert_nil response.headers["Clear-Site-Data"]
      end
      visa.stub(:logout_status, decision) do
        BaseFapiVisaClient.stub(:new, visa) do
          get "/sign/out/completion", params: { ri: "jp", state: fields.fetch("state") }, headers: browser_headers
        end
      end

      if replacement
        assert_response :conflict
        assert_nil response.location
        assert_nil response.headers["Clear-Site-Data"]
        [OidcRpBrowserCredentialContract::ACCESS_COOKIE, OidcRpBrowserCredentialContract::REFRESH_COOKIE,
         cookie_name,].each { |name| assert_no_set_cookie name }
        assert_not_predicate original.reload, :active?
        assert_predicate model.includes(:op_session_binding).find_by!(public_id: replacement), :active?
        assert_equal replacement, cookies[cookie_name]
      elsif outcome == "stopped"
        assert_response :success
        assert_select "h1", I18n.t("sign.shared.sign_out.completed_title")
        assert_equal '"cache", "storage"', response.headers["Clear-Site-Data"]
        [OidcRpBrowserCredentialContract::ACCESS_COOKIE, OidcRpBrowserCredentialContract::REFRESH_COOKIE,
         cookie_name,].each { |name| assert_cookie_deleted name }
        assert_not_predicate original.reload, :active?
      else
        assert_response :see_other
        assert_nil response.headers["Clear-Site-Data"]
        [OidcRpBrowserCredentialContract::ACCESS_COOKIE, OidcRpBrowserCredentialContract::REFRESH_COOKIE,
         cookie_name,].each { |name| assert_no_set_cookie name }
        assert_equal "/dashboard", URI.parse(response.location).path
        assert_predicate original.reload, :active?
      end
    end
  end
  private

  def replacement_session(realm, host, cookie_name)
    headers =
      if realm == :app
        as_user_headers(@app_users.fetch(1), host:, select_available_app_persona: false)
      else
        as_staff_headers(@org_staff.fetch(1), host:)
      end
    id = Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).fetch(cookie_name)
    cookies[cookie_name] = id
    id
  end
end

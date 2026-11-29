# frozen_string_literal: true

require "test_helper"

class Base::App::RpRootFeatureRefusalTest < ActionDispatch::IntegrationTest
  test "a valid local RP session cannot issue or register credentials without Access authority" do
    actor = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    original_counts = [ClientSecretCredential.count, ClientSecretIssuance.count, ClientTotpCredential.count,
                       ClientPasskey.count, RpStepUpState.count,]

    as_rp_cell("base-app-ww") do
      headers = as_user_headers(actor, host:)
      session_id = Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).fetch(
        OidcRpBrowserCredentialContract::SESSION_COOKIE,
      )
      pt = ActiveSupport::MessageVerifier.new(
        Rails.application.key_generator.generate_key("path_target_token", 32),
        digest: "SHA256", serializer: JSON, url_safe: true,
      ).generate(
        {
          "flow" => "step_up.bootstrap",
          "surface" => "app",
          "session_nonce" => session_id,
          "pt" => "/identity/telephones",
        },
        purpose: :path_target, expires_in: 15.minutes,
      )
      post "/identity/secrets", params: { ri: "jp" }, headers: headers

      assert_response :unauthorized
      assert_equal "settings_secret_view", response.headers["X-Step-Up-Scope"]
      get "/verification", params: { ri: "jp", scope: "settings_secret_credential" }, headers: headers

      assert_response :service_unavailable
      [
        [:get, "/identity/secrets/new"],
        [:get, "/identity/secrets/unavailable/edit"],
        [:patch, "/identity/secrets/unavailable"],
        [:delete, "/identity/secrets/unavailable"],
        [:get, "/secret_issuances/unavailable"],
        [:patch, "/secret_issuances/unavailable"],
        [:delete, "/secret_issuances/unavailable"],
        [:post, "/secret_issuances/unavailable/reattempt"],
        [:post, "/secret_issuances/unavailable/presentation"],
      ].each do |method, path|
        process(method, path, params: { ri: "jp" }, headers: headers)

        if path.start_with?("/identity/secrets")
          assert_response :unauthorized
          assert_equal "settings_secret_view", response.headers["X-Step-Up-Scope"]
        else
          assert_response :service_unavailable, "#{method.upcase} #{path} must fail closed"
          assert_equal I18n.t("auth.rp_feature_unavailable"), response.body
        end

        assert_includes response.headers["Cache-Control"], "no-store"
      end

      post "/verification", params: { ri: "jp", scope: "settings_telephone", pt: pt }, headers: headers

      assert_response :service_unavailable
      assert_includes response.headers["Cache-Control"], "no-store"
    end

    assert_equal original_counts, [ClientSecretCredential.count, ClientSecretIssuance.count, ClientTotpCredential.count,
                                   ClientPasskey.count, RpStepUpState.count,]
  end
end

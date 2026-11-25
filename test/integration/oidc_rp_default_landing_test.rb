# frozen_string_literal: true

require "test_helper"

class OidcRpDefaultLandingTest < ActionDispatch::IntegrationTest
  test "Base App starts a FAPI login with the dashboard as its default return path" do
    hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    host! hosts.base_service.host
    https!
    origin = Oidc::AcmeServiceOrigin.from_configured_host(hosts.visa_service.host, default_scheme: "https")
    visa = BaseFapiVisaClient.new(origin:, realm: :app)
    authorization_url = "#{origin.origin}/oauth/authorize"
    get "/sign", params: { ri: "jp" }

    assert_response :success

    csrf_token = css_select("input[name='authenticity_token']").sole["value"]
    visa.stub(:push, authorization_url) do
      BaseFapiVisaClient.stub(:new, visa) do
        post "/sign", params: { ri: "jp", authenticity_token: csrf_token }, headers: {
          "Origin" => request.base_url, "Sec-Fetch-Site" => "same-origin",
        }
      end
    end

    assert_response :see_other
    assert_equal authorization_url, response.location
    handle = cookies[BaseFapiSlotCookieValue::NAME]
    digest = RpLoginAttempt.handle_digest!(handle)
    attempt = RpLoginAttempt.active.find_by!(handle_digest: digest, client_id: RpLoginAttempt::CLIENT_ID)

    assert_equal "/dashboard?ri=jp", attempt.return_path
  end
end

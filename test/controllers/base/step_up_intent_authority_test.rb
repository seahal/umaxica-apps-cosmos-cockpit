# frozen_string_literal: true

require "test_helper"
require_relative "../../support/rp_cell_session_helper"
require_relative "../../support/outbound_http_stub"

class BaseStepUpIntentAuthorityTest < ActionDispatch::IntegrationTest
  include RpCellSessionHelper
  include OutboundHttpStub

  self.fixture_table_names = []
  test "APP ordinary verification fails closed when its authorization endpoint is unavailable" do
    actor = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    ClientPasskey.create!(
      user: actor,
      webauthn_id: SecureRandom.uuid,
      external_id: SecureRandom.uuid,
      public_key: "step-up-intent-authority-passkey",
      sign_count: 0,
      description: "Step-up intent test passkey",
      status_id: ClientPasskeyStatus::ACTIVE,
    )
    base_host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! base_host
    https!

    as_rp_cell("base-app-ww") do
      headers = as_user_headers(actor, host: base_host)
      session_id = Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).fetch(
        OidcRpBrowserCredentialContract::SESSION_COOKIE,
      )
      rp_session = RpBaseAppSession.find_by!(public_id: session_id)

      get base_app_verification_path(ri: "jp"), headers: headers

      assert_response :success
      states_before = RpStepUpState.where(rp_session:).count
      outbox_before = RpStepUpAuditOutbox.count

      visa =
        Faraday::Adapter::Test::Stubs.new do |stub|
          stub.get("/.well-known/openid-configuration") { raise Faraday::ConnectionFailed, "Visa unavailable" }
        end
      stub_outbound_http(visa) do
        post base_app_verification_path(ri: "jp"), params: { return_target: "/settings/birthdate" }, headers:
      end

      assert_response :service_unavailable
      visa.verify_stubbed_calls

      assert_equal states_before + 1, RpStepUpState.where(rp_session:).count
      assert_equal outbox_before + 2, RpStepUpAuditOutbox.count
    end
  end

  private

  def seed_rp_browser_session(client:, actor:, sid:, absolute_expires_at:)
    seed_rp_cell_session(
      cell: RpCellBinding.for_client(client.client_id), issuer: rp_test_issuer_for(client),
      subject: actor.public_id, sid:, absolute_expires_at:,
    )
  end
end

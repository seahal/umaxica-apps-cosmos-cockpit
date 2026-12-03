# frozen_string_literal: true

require "test_helper"
require_relative "../support/rp_cell_session_helper"
require_relative "../support/outbound_http_stub"

class BaseStepUpStartTest < ActionDispatch::IntegrationTest
  include RpCellSessionHelper
  include OutboundHttpStub

  test "Base APP step-up records refusal on a Visa outage and rejects an unbound callback" do
    actor = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    ClientPasskey.create!(
      user: actor,
      webauthn_id: SecureRandom.uuid,
      external_id: SecureRandom.uuid,
      public_key: "base-app-step-up-public-key",
      sign_count: 0,
      description: "Step-up test passkey",
      status_id: ClientPasskeyStatus::ACTIVE,
    )
    host! ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    https!

    as_rp_cell("base-app-ww") do
      headers = as_user_headers(actor, host: ENV.fetch("PUBLIC_BASE_SERVICE_URL"))
      local_id = Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).fetch(
        OidcRpBrowserCredentialContract::SESSION_COOKIE,
      )
      rp_session = RpBaseAppSession.find_by!(public_id: local_id)
      initial_states = RpStepUpState.where(rp_session:).count
      initial_outboxes = RpStepUpAuditOutbox.count

      get base_app_verification_path(ri: "jp"), headers: headers

      assert_response :success
      assert_includes response.headers.fetch("Cache-Control"), "private"
      assert_includes response.headers.fetch("Cache-Control"), "no-store"
      assert_includes response.body, '"return_target":"/identity"'
      assert_equal initial_states, RpStepUpState.where(rp_session:).count
      assert_equal initial_outboxes, RpStepUpAuditOutbox.count

      ["https://attacker.example/", "//attacker.example", "/sign/out", "", ["/identity"]].each do |target|
        post base_app_verification_path(ri: "jp"), params: { return_target: target }, headers: headers

        assert_response :bad_request, target.inspect
        assert_equal initial_states, RpStepUpState.where(rp_session:).count
        assert_equal initial_outboxes, RpStepUpAuditOutbox.count
      end

      stub_visa_unavailable do
        post base_app_verification_path(ri: "jp"), params: { return_target: "/settings/birthdate" }, headers: headers
      end

      assert_response :service_unavailable
      assert_equal "text/plain", response.media_type
      assert_equal I18n.t("oidc_rp.retry_later", locale: :ja), response.body
      assert_includes response.headers.fetch("Cache-Control"), "private"
      assert_includes response.headers.fetch("Cache-Control"), "no-store"
      assert_equal [RpStepUpStateStatus::REFUSED], RpStepUpState.where(rp_session:).pluck(:state_id)
      assert_equal initial_outboxes + 2, RpStepUpAuditOutbox.count
      assert_nil rp_session.reload.revoked_at

      get base_app_verification_oidc_callback_path(ri: "jp"), headers: headers

      assert_response :conflict
      assert_equal [RpStepUpStateStatus::REFUSED], RpStepUpState.where(rp_session:).pluck(:state_id)
      assert_equal initial_outboxes + 2, RpStepUpAuditOutbox.count
      assert_nil rp_session.reload.revoked_at
    end
  end

  test "Base ORG step-up records refusal on a Visa outage and rejects an unbound callback" do
    actor = Operator.create!(
      security_mode_id: SecurityModeConfigurable::ADVANCED,
      status_id: OperatorStatus::ACTIVE,
      visibility_id: OperatorVisibility::STAFF,
    )
    2.times do
      OperatorPasskey.create!(
        staff: actor,
        webauthn_id: SecureRandom.uuid,
        external_id: SecureRandom.uuid,
        public_key: "base-org-step-up-public-key",
        sign_count: 0,
        description: "Step-up test passkey",
        status_id: OperatorPasskeyStatus::ACTIVE,
      )
    end
    host! ENV.fetch("PUBLIC_BASE_STAFF_URL")
    https!

    as_rp_cell("base-org-ww") do
      headers = as_staff_headers(actor, host: ENV.fetch("PUBLIC_BASE_STAFF_URL"))
      local_id = Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).fetch(
        OidcRpBrowserCredentialContract::SESSION_COOKIE,
      )
      rp_session = RpBaseOrgSession.find_by!(public_id: local_id)

      stub_visa_unavailable do
        post base_org_verification_path(ri: "jp"), params: { return_target: "/settings/birthdate" }, headers: headers
      end

      assert_response :service_unavailable
      assert_equal "text/plain", response.media_type
      assert_equal I18n.t("oidc_rp.retry_later", locale: :ja), response.body
      assert_equal [RpBaseOrgStepUpStateStatus::REFUSED], RpBaseOrgStepUpState.where(rp_session:).pluck(:state_id)
      assert_equal 2, RpBaseOrgStepUpAuditOutbox.count
      assert_nil rp_session.reload.revoked_at

      get base_org_verification_oidc_callback_path(ri: "jp"), headers: headers

      assert_response :conflict
      assert_equal [RpBaseOrgStepUpStateStatus::REFUSED], RpBaseOrgStepUpState.where(rp_session:).pluck(:state_id)
      assert_equal 2, RpBaseOrgStepUpAuditOutbox.count
      assert_nil rp_session.reload.revoked_at
    end
  end

  test "Base ORG step-up is unavailable without Access-owned proof and creates no RP state" do
    actor = Operator.create!(
      security_mode_id: SecurityModeConfigurable::ADVANCED,
      status_id: OperatorStatus::ACTIVE,
      visibility_id: OperatorVisibility::STAFF,
    )
    host! ENV.fetch("PUBLIC_BASE_STAFF_URL")
    https!

    as_rp_cell("base-org-ww") do
      headers = as_staff_headers(actor, host: ENV.fetch("PUBLIC_BASE_STAFF_URL"))
      local_id = Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).fetch(
        OidcRpBrowserCredentialContract::SESSION_COOKIE,
      )
      rp_session = RpBaseOrgSession.find_by!(public_id: local_id)
      states_before = RpBaseOrgStepUpState.where(rp_session:).count
      outboxes_before = RpBaseOrgStepUpAuditOutbox.count

      post base_org_verification_path(ri: "jp"), params: { return_target: "/settings/birthdate" }, headers: headers

      assert_response :service_unavailable
      assert_equal "text/plain", response.media_type
      assert_equal I18n.t("oidc_rp.retry_later", locale: :ja), response.body
      assert_equal states_before, RpBaseOrgStepUpState.where(rp_session:).count
      assert_equal outboxes_before, RpBaseOrgStepUpAuditOutbox.count
    end
  end

  private

  def seed_rp_browser_session(client:, actor:, sid:, absolute_expires_at:)
    seed_rp_cell_session(
      cell: RpCellBinding.for_client(client.client_id), issuer: rp_test_issuer_for(client),
      subject: actor.public_id, sid:, absolute_expires_at:,
    )
  end

  def stub_visa_unavailable(&)
    attempts = []
    fail_request =
      lambda do |request|
        attempts << request.url.path
        raise Faraday::ConnectionFailed, "Visa unavailable"
      end
    stubs =
      Faraday::Adapter::Test::Stubs.new do |stub|
        stub.get("/.well-known/openid-configuration", &fail_request)
        stub.post("/oauth/par", &fail_request)
      end
    stub_outbound_http(stubs, &)

    assert_equal 1, attempts.size
  end
end

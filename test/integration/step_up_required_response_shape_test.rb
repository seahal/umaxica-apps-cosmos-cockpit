# typed: false
# frozen_string_literal: true

require "test_helper"
require "active_record/testing/query_assertions"

# A protected RP resource returns the RFC 9470 challenge only after its resource policy allows the
# request. Document requests redirect to verification; scripted requests get localized text.
class StepUpRequiredResponseShapeTest < ActionDispatch::IntegrationTest
  include ActiveRecord::Assertions::QueryAssertions

  self.fixture_table_names = []

  STEP_UP_CHALLENGE_HEADER = 'Bearer error="insufficient_user_authentication", ' \
                             'error_description="step-up authentication is required", ' \
                             'acr_values="https://visa.umaxica.app/acr/reauthentication", max_age="300"'

  setup do
    @test_client = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
      birthdate: Date.new(1990, 1, 1),
    )
    ClientPasskey.create!(
      user: @test_client,
      webauthn_id: "step-up-response-client-#{SecureRandom.hex(8)}",
      public_key: "step-up-response-client-public-key",
      sign_count: 0,
      description: "Step-up response test Passkey",
      status_id: ClientPasskeyStatus::ACTIVE,
    )
    @test_operator = Operator.create!(
      security_mode_id: SecurityModeConfigurable::ADVANCED,
      status_id: OperatorStatus::ACTIVE,
      visibility_id: OperatorVisibility::STAFF,
    )
    2.times do |index|
      OperatorPasskey.create!(
        staff: @test_operator,
        webauthn_id: "step-up-response-#{index}-#{SecureRandom.hex(8)}",
        external_id: SecureRandom.uuid,
        public_key: "step-up-response-public-key-#{index}",
        sign_count: 0,
        description: "Step-up response test Passkey #{index + 1}",
        status_id: OperatorPasskeyStatus::ACTIVE,
      )
    end
  end

  test "an APP document redirects to verification only for its own existing Passkey" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    headers = as_user_headers(@test_client, host:).merge(
      "Accept" => "text/html", "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document",
    )
    passkey = @test_client.client_passkeys.active.sole

    get base_app_identity_passkeys_url(ri: "jp", host:), headers: headers

    assert_response :success
    assert_includes response.body, passkey.public_id

    get base_app_identity_passkey_url(SecureRandom.alphanumeric(21), ri: "jp", host:), headers: headers

    assert_response :not_found
    assert_nil response.location
    assert_nil response.headers["WWW-Authenticate"]

    path = base_app_identity_passkey_path(passkey.public_id)
    get base_app_identity_passkey_url(passkey.public_id, ri: "jp", host:), headers: headers

    assert_document_redirect_to_entry(base_app_verification_path(return_target: path, ri: "jp"), path, headers:)

    install_step_up_evidence("base-app-ww", headers:, return_target: path)
    get base_app_identity_passkey_url(passkey.public_id, ri: "jp", host:), headers: headers

    assert_response :success
    assert_equal "base/app/identity/passkeys/show", inertia_page.fetch("component")
  end

  test "an APP Inertia request receives a challenge without external navigation" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    headers = as_user_headers(@test_client, host:).merge(
      "Accept" => "text/html", "X-Inertia" => "true", "X-Inertia-Version" => InertiaRails.configuration.version,
    )
    passkey = @test_client.client_passkeys.active.sole

    get base_app_identity_passkey_url(passkey.public_id, ri: "jp", host:), headers: headers

    assert_plain_text_challenge
  end

  test "APP birthdate and passkey detail each resolve the canonical client once" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    headers = as_user_headers(@test_client, host:).merge(
      "Accept" => "text/html", "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document",
    )
    passkey = @test_client.client_passkeys.active.sole
    urls = [
      base_app_identity_birthdate_url(ri: "jp", host:),
      base_app_identity_passkey_url(passkey.public_id, ri: "jp", host:),
    ]

    urls.each do |url|
      assert_queries_match(/SELECT "clients"\.\* FROM "clients" WHERE "clients"\."public_id" =/, count: 1) do
        get url, headers: headers
      end

      assert_response :see_other
      assert_nil response.headers["WWW-Authenticate"]
    end
  end

  test "ORG documents redirect to verification for Passkey and birthdate details" do
    host = ENV.fetch("PUBLIC_BASE_STAFF_URL")
    headers = as_staff_headers(@test_operator, host:).merge(
      "Accept" => "text/html", "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document",
    )
    passkey = @test_operator.operator_passkeys.active.first

    get base_org_identity_passkeys_url(ri: "jp", host:), headers: headers

    assert_response :success
    @test_operator.operator_passkeys.active.each do |active_passkey|
      assert_includes response.body, active_passkey.external_id
    end

    get base_org_identity_passkey_url(SecureRandom.alphanumeric(21), ri: "jp", host:), headers: headers

    assert_response :not_found
    assert_nil response.location
    assert_nil response.headers["WWW-Authenticate"]

    protected_pages = {
      base_org_identity_passkey_path(passkey.external_id) => "base/org/identity/passkeys/show",
      base_org_identity_birthdate_path => "base/org/identity/birthdates/show",
    }
    protected_pages.each_key do |path|
      get "#{path}?ri=jp", headers: headers

      assert_document_redirect_to_entry(base_org_verification_path(return_target: path, ri: "jp"), path, headers:)
    end

    install_step_up_evidence("base-org-ww", headers:, return_target: protected_pages.keys.first)
    protected_pages.each do |path, component|
      get "#{path}?ri=jp", headers: headers

      assert_response :success
      assert_equal component, inertia_page.fetch("component")
    end
  end

  test "an ORG service worker re-fetch receives the plain-text challenge" do
    host = ENV.fetch("PUBLIC_BASE_STAFF_URL")
    headers = as_staff_headers(@test_operator, host:).merge(
      "Accept" => "text/html", "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "empty",
    )

    get base_org_identity_birthdate_url(ri: "jp", host:), headers: headers

    assert_plain_text_challenge
  end

  test "an ORG scripted request receives localized plain text and the challenge" do
    host = ENV.fetch("PUBLIC_BASE_STAFF_URL")
    headers = as_staff_headers(@test_operator, host:).merge(
      "Accept" => "text/html",
      "X-Requested-With" => "XMLHttpRequest",
    )
    passkey = @test_operator.operator_passkeys.active.first

    get base_org_identity_passkey_url(passkey.external_id, ri: "jp", host:), headers: headers

    assert_plain_text_challenge
  end

  test "an APP actor cannot create a withdrawal flow while Access admission is unavailable" do
    actor = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    headers = as_user_headers(actor, host:).merge("Accept" => "application/json")

    assert_no_difference "ClientWithdrawalFlow.count" do
      patch base_app_identity_withdrawal_url(ri: "jp", host:), params: { ack_schedule_purge: "1" }, headers:, as: :json
    end

    assert_response :service_unavailable
    assert_equal I18n.t("auth.rp_feature_unavailable"), response.parsed_body.fetch("error")
  end

  private

  def inertia_page
    JSON.parse(css_select("script[data-page='app']").sole.text)
  end

  def assert_document_redirect_to_entry(entry_path, return_target, headers:)
    assert_response :see_other
    assert_equal "#{request.base_url}#{entry_path}", response.location
    assert_equal "private, no-store", response.headers.fetch("Cache-Control")
    assert_nil response.headers["WWW-Authenticate"]
    assert_nil response.headers["X-Inertia-Location"]
    assert_empty response.body

    assert_no_queries_match(/\b(?:INSERT INTO|UPDATE|DELETE FROM)\b/i) do
      follow_redirect!(headers:)
    end

    assert_response :success
    assert_predicate request, :get?
    assert_equal "/verification", request.path
    assert_equal return_target, inertia_page.dig("props", "form", "return_target")
  end

  def assert_plain_text_challenge
    assert_response :unauthorized
    assert_equal "text/plain", response.media_type
    assert_equal I18n.t("auth.step_up.challenge.description"), response.body
    assert_equal STEP_UP_CHALLENGE_HEADER, response.headers.fetch("WWW-Authenticate")
    assert_equal "private, no-store", response.headers.fetch("Cache-Control")
    assert_nil response.headers["X-Inertia-Location"]
    assert_nil response.location
  end

  def install_step_up_evidence(client_id, headers:, return_target:)
    cell = RpStepUpCellRegistry.fetch(RpCellBinding.for_client(client_id))
    session_id = Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).fetch(
      OidcRpBrowserCredentialContract::SESSION_COOKIE,
    )
    rp_session = cell.session_class.find_by!(public_id: session_id)
    now = cell.record_class.database_now
    state = cell.state_class.create!(
      public_id: SecureRandom.alphanumeric(21), rp_session:,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:test-value",
      issuer: rp_session.op_session_binding.issuer, realm: cell.cell.realm, client_id:, return_target:,
      initiating_generation: rp_session.installed_generation,
      state_id: cell.status_class::PENDING, expires_at: now + 15.minutes,
    )
    evidence_class = (client_id == "base-app-ww") ? RpBaseAppSessionStepUpEvidence : RpBaseOrgSessionStepUpEvidence
    evidence_class.create!(
      rp_session:, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR, amr: ["passkey"],
      auth_time: now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
  end
end

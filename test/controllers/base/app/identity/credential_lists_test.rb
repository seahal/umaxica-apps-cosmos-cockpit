# frozen_string_literal: true

require "test_helper"

class Base::App::Identity::CredentialListsTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  setup do
    @host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! @host
    https!
    @client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    @headers = as_user_headers(@client, host: @host, select_available_app_persona: false)
    install_current_evidence
  end

  test "empty credential lists expose the common index contract and valid add actions" do
    assert_empty_list(
      base_app_identity_passkeys_path(ri: "jp"), "base/app/identity/passkeys/index",
      column_count: 1,
      add_path: new_base_app_identity_passkey_enrollment_path(ri: "jp"),
    )
    assert_empty_list(
      base_app_identity_emails_path(ri: "jp"), "base/app/identity/emails/index",
      column_count: 2,
      add_path: new_base_app_identity_first_enrollment_admission_path(kind: "email", ri: "jp"),
    )
    assert_empty_list(
      base_app_identity_totps_path(ri: "jp"), "base/app/identity/totps/index",
      column_count: 3,
      add_path: new_base_app_identity_first_enrollment_admission_path(kind: "totp", ri: "jp"),
    )
    assert_empty_list(
      base_app_identity_telephones_path(ri: "jp"), "base/app/identity/telephones/index", column_count: 2,
    )
    assert_empty_list(
      base_app_secrets_path(ri: "jp"), "base/app/secrets/index", column_count: 1,
                                                                 add_path: new_base_app_secret_path(ri: "jp"),
    )
  end

  test "an existing passkey disables first email and TOTP enrollment actions" do
    ClientPasskey.create!(user: @client, webauthn_id: SecureRandom.urlsafe_base64(32), public_key: "test-public-key")

    assert_empty_list(base_app_identity_emails_path(ri: "jp"), "base/app/identity/emails/index", column_count: 2)
    assert_empty_list(base_app_identity_totps_path(ri: "jp"), "base/app/identity/totps/index", column_count: 3)
  end

  private

  def install_current_evidence
    cookies = Rack::Utils.parse_cookies_header(@headers.fetch("Cookie"))
    session = RpBaseAppSession.includes(:op_session_binding).find_by!(
      public_id: cookies.fetch(OidcRpBrowserCredentialContract::SESSION_COOKIE),
    )
    now = RpBaseAppRecord.database_now
    state = RpStepUpState.create!(
      public_id: PublicId.generate, rp_session: session,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:matrix", issuer: session.op_session_binding.issuer,
      realm: "APP", client_id: "base-app-ww", return_target: "/identity",
      initiating_generation: session.installed_generation,
      state_id: RpStepUpStateStatus::PENDING, expires_at: now + 5.minutes,
    )
    RpBaseAppSessionStepUpEvidence.create!(
      rp_session: session, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["passkey"], auth_time: now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
  end

  def assert_empty_list(path, component, column_count:, add_path: nil)
    get(path, headers: @headers)

    assert_response :success
    assert_equal component, inertia_component
    props = inertia_props

    assert_predicate props.fetch("title"), :present?
    assert_predicate props.fetch("description"), :present?
    assert_equal base_app_identity_path(ri: "jp"), props.dig("back_link", "href")
    assert_equal column_count, props.fetch("columns").size
    assert_empty props.fetch("rows")
    assert_predicate props.fetch("empty_message"), :present?

    if add_path
      assert_equal add_path, props.dig("add_link", "href")
      assert_not props.key?("add_unavailable_message")
    else
      assert_not props.key?("add_link")
      assert_predicate props.fetch("add_unavailable_message"), :present?
    end
  end
end

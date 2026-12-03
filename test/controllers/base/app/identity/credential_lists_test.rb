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
      add_path: new_base_app_identity_email_enrollment_path(ri: "jp"),
    )
    assert_empty_list(
      base_app_identity_totps_path(ri: "jp"), "base/app/identity/totps/index",
      column_count: 3,
      add_path: new_base_app_identity_totp_enrollment_path(ri: "jp"),
    )
    assert_empty_list(
      base_app_identity_telephones_path(ri: "jp"), "base/app/identity/telephones/index", column_count: 2,
    )
    assert_empty_list(
      base_app_secrets_path(ri: "jp"), "base/app/secrets/index", column_count: 1,
                                                                 add_path: new_base_app_secret_path(ri: "jp"),
    )
  end

  test "an existing passkey offers Step-Up-gated email and TOTP addition" do
    ClientPasskey.create!(user: @client, webauthn_id: SecureRandom.urlsafe_base64(32), public_key: "test-public-key")

    assert_empty_list(
      base_app_identity_emails_path(ri: "jp"), "base/app/identity/emails/index",
      column_count: 2,
      add_path: new_base_app_identity_email_enrollment_path(ri: "jp"),
    )
    assert_empty_list(
      base_app_identity_totps_path(ri: "jp"), "base/app/identity/totps/index",
      column_count: 3,
      add_path: new_base_app_identity_totp_enrollment_path(ri: "jp"),
    )
  end

  test "two slot-consuming TOTPs remove the TOTP addition action" do
    ClientPasskey.create!(user: @client, webauthn_id: SecureRandom.urlsafe_base64(32), public_key: "test-public-key")
    2.times do
      ClientTotpCredential.create_for_user!(
        user: @client, private_key: ROTP::Base32.random_base32,
        user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
      )
    end

    get base_app_identity_totps_path(ri: "jp"), headers: @headers

    assert_response :success
    assert_nil inertia_props["add_link"]
    assert_equal I18n.t("base.app.credential_lists.totp.add_unavailable"), inertia_props["add_unavailable_message"]
  end

  test "a revoked-only history explains why another authenticator cannot be added" do
    ClientTotpCredential.create_for_user!(
      user: @client, private_key: ROTP::Base32.random_base32,
      user_identity_totp_credential_status_id: ClientTotpCredentialStatus::REVOKED,
    )

    get base_app_identity_totps_path(ri: "jp"), headers: @headers

    assert_response :success
    assert_nil inertia_props["add_link"]
    assert_equal I18n.t("auth.step_up.recovery_required"), inertia_props["add_unavailable_message"]
  end

  test "a TOTP is removed only while another Step-Up method remains" do
    only = install_totp

    delete base_app_identity_totp_path(only.public_id, ri: "jp"), headers: @headers

    assert_response :unprocessable_content
    assert_equal ClientTotpCredentialStatus::ACTIVE, only.reload.user_identity_totp_credential_status_id
    assert_predicate inertia_props.dig("removal", "blocked_reason"), :present?

    other = install_totp
    get base_app_identity_totp_path(only.public_id, ri: "jp"), headers: @headers

    assert_response :success
    assert_equal base_app_identity_totp_path(only.public_id, ri: "jp"), inertia_props.dig("removal", "action")

    delete base_app_identity_totp_path(only.public_id, ri: "jp"), headers: @headers

    assert_redirected_to base_app_identity_totps_path(ri: "jp"), status: :see_other
    assert_equal ClientTotpCredentialStatus::DELETED, only.reload.user_identity_totp_credential_status_id
    assert_equal ClientTotpCredentialStatus::ACTIVE, other.reload.user_identity_totp_credential_status_id

    delete base_app_identity_totp_path(only.public_id, ri: "jp"), headers: @headers

    assert_response :not_found
  end

  test "an email is removed only while another way to sign in remains" do
    email = ClientEmail.create!(
      user: @client, address: "list-removal-#{SecureRandom.hex(4)}@example.test",
      user_email_status_id: ClientEmailStatus::VERIFIED, binding_finalized_at: Client.database_now,
    )
    edit_path = edit_base_app_identity_email_path(email.public_id, ri: "jp")

    delete base_app_identity_email_path(email.public_id, ri: "jp"), headers: @headers

    assert_response :unprocessable_content
    assert_predicate email.reload, :binding_effective?
    assert_predicate inertia_props.dig("removal", "blocked_reason"), :present?
    assert_empty inertia_props.fetch("error_messages")

    passkey = @client.client_passkeys.create!(
      webauthn_id: SecureRandom.uuid, public_key: "list-email-removal", uv_verified_at: Client.database_now,
    )
    ClientPasskeyCredentialRecord.create!(
      client_passkey: passkey, credential_record_jwt: "signed-fixture",
      credential_record_digest: SecureRandom.hex(32), version: 1, created_at: Client.database_now,
    )
    @client.client_telephones.create!(
      number: "+819012345690", user_identity_telephone_status_id: ClientTelephoneStatus::VERIFIED,
      binding_finalized_at: Client.database_now,
    )
    get edit_path, headers: @headers

    assert_response :success
    assert_equal base_app_identity_email_path(email.public_id, ri: "jp"), inertia_props.dig("removal", "action")

    delete base_app_identity_email_path(email.public_id, ri: "jp"), headers: @headers

    assert_redirected_to base_app_identity_emails_path(ri: "jp"), status: :see_other
    assert_predicate email.reload, :binding_released?
    assert_not_includes response.body, email.address

    get edit_path, headers: @headers

    assert_response :success
    assert_nil inertia_props["removal"]

    delete base_app_identity_email_path(email.public_id, ri: "jp"), headers: @headers

    assert_response :not_found
  end

  test "another client's email cannot be removed" do
    stranger = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    email = ClientEmail.create!(
      user: stranger, address: "stranger-#{SecureRandom.hex(4)}@example.test",
      user_email_status_id: ClientEmailStatus::VERIFIED, binding_finalized_at: Client.database_now,
    )

    delete base_app_identity_email_path(email.public_id, ri: "jp"), headers: @headers

    assert_response :not_found
    assert_predicate email.reload, :binding_effective?
  end

  test "another client's TOTP cannot be removed" do
    stranger = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    totp = install_totp(user: stranger)
    install_totp(user: stranger)

    delete base_app_identity_totp_path(totp.public_id, ri: "jp"), headers: @headers

    assert_response :not_found
    assert_equal ClientTotpCredentialStatus::ACTIVE, totp.reload.user_identity_totp_credential_status_id
  end

  private

  def install_totp(user: @client)
    ClientTotpCredential.create_for_user!(
      user:, private_key: ROTP::Base32.random_base32,
      user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
    )
  end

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

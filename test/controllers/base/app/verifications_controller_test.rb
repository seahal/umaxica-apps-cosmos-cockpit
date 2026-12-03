# frozen_string_literal: true

require "test_helper"

class Base::App::VerificationsControllerTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  setup do
    @host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! @host
    https!
    @actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
  end

  test "step-up page states that no method is registered and offers all three first registrations in Normal mode" do
    get base_app_verification_path(return_target: "/identity/social/google", ri: "jp"), headers: headers_for(@actor)

    assert_response :success
    assert_nil inertia_props.fetch("form")
    assert_equal I18n.t("auth.step_up.no_available_methods"), inertia_props.dig("unavailable", "message")
    assert_equal(
      [
        new_base_app_identity_passkey_enrollment_path(ri: "jp"),
        new_base_app_identity_email_enrollment_path(ri: "jp"),
        new_base_app_identity_totp_enrollment_path(ri: "jp"),
      ],
      inertia_props.dig("unavailable", "registrations").pluck("href"),
    )
    assert_includes response.headers.fetch("Cache-Control"), "no-store"
  end

  test "step-up page states that no method is registered without a registration link after credential history" do
    ClientTotpCredential.create_for_user!(
      user: @actor, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::REVOKED,
      title: "Revoked authenticator", private_key: ROTP::Base32.random_base32,
    )

    get base_app_verification_path(return_target: "/identity/social/google", ri: "jp"), headers: headers_for(@actor)

    assert_response :success
    assert_nil inertia_props.fetch("form")
    assert_equal I18n.t("auth.step_up.recovery_required"), inertia_props.dig("unavailable", "message")
    assert_empty inertia_props.dig("unavailable", "registrations")
  end

  test "cancel uses safe unprotected pages and falls back without creating a ceremony" do
    headers = headers_for(@actor)
    {
      "/identity/sessions" => "/identity/sessions",
      "/identity/emails" => base_app_identity_path(ri: "jp"),
      "/identity/social/google/edit" => base_app_identity_path(ri: "jp"),
      "//other.example/identity" => base_app_identity_path(ri: "jp"),
    }.each do |target, expected|
      assert_no_difference "RpStepUpState.count" do
        get(base_app_verification_path(return_target: "/identity/birthdate", cancel_target: target, ri: "jp"), headers:)
      end

      assert_response :success
      assert_equal expected, inertia_props.dig("cancel", "href")
    end
  end

  test "step-up page offers the ceremony form and no unavailable notice when a method is usable" do
    ClientTotpCredential.create_for_user!(
      user: @actor, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
      title: "Authenticator", private_key: ROTP::Base32.random_base32,
    )

    get base_app_verification_path(return_target: "/identity/social/google", ri: "jp"), headers: headers_for(@actor)

    assert_response :success
    assert_nil inertia_props.fetch("unavailable")
    assert_equal "/identity/social/google", inertia_props.dig("form", "return_target")
  end

  test "step-up page describes each protected Base App purpose when no method is available" do
    headers = headers_for(@actor)
    id = "a" * PublicId::GENERATION_SIZE
    cases = {
      base_app_identity_birthdate_path => "View your date of birth",
      edit_base_app_identity_email_path(id) => "Change email preferences",
      "/identity/mfa/challenge" => "MFA challenge",
      new_base_app_identity_passkey_enrollment_path => "Add a passkey",
      edit_base_app_identity_passkey_path(id) => "Manage a passkey",
      base_app_secret_issuance_path(id) => "Manage a secret issuance",
      new_base_app_secret_path => "Manage a secret",
      base_app_identity_sessions_path => "Sign out other sessions",
      base_app_identity_social_path("google") => "Link a social account",
      edit_base_app_identity_social_path("apple") => "Unlink a social account",
      base_app_identity_totp_path(id) => "Manage an authenticator app",
      new_base_app_identity_withdrawal_path => "Manage account withdrawal",
    }

    cases.each do |return_target, expected_title|
      get(base_app_verification_path(return_target:, ri: "jp", lx: "en"), headers:)

      assert_response :success
      assert_nil inertia_props.fetch("form")
      assert_equal expected_title, inertia_props.fetch("title"), return_target
      assert_predicate inertia_props.fetch("description"), :present?
    end
  end

  test "MFA purpose discloses sign-out before submission in Japanese" do
    ClientTotpCredential.create_for_user!(
      user: @actor, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
      title: "Authenticator", private_key: ROTP::Base32.random_base32,
    )

    get base_app_verification_path(return_target: "/identity/mfa/challenge", ri: "jp", lx: "ja"),
        headers: headers_for(@actor)

    assert_response :success
    assert_equal "/identity/mfa/challenge", inertia_props.dig("form", "return_target")
    assert_equal "MFA チャレンジ", inertia_props.fetch("title")
    assert_includes inertia_props.fetch("description"), "現在のセッションからログアウト"
  end

  test "unmapped valid paths use generic copy regardless of the submitted scope" do
    headers = headers_for(@actor)

    ["/identity", "/identity/telephones", "/identity/mfa/challenge/extra"].each do |return_target|
      get(base_app_verification_path(return_target:, scope: "settings_mfa", ri: "jp", lx: "en"), headers:)

      assert_response :success
      assert_equal "Verify your identity", inertia_props.fetch("title")
      assert_equal(
        I18n.t("sign.app.verification.purpose.generic.description", locale: :en),
        inertia_props.fetch("description"),
      )
    end
  end

  test "invalid return targets are rejected before purpose selection" do
    headers = headers_for(@actor)

    ["", "//example.com/identity/mfa/challenge", "/identity/../mfa/challenge"].each do |return_target|
      get(base_app_verification_path(return_target:, ri: "jp"), headers:)

      assert_response :bad_request
    end
  end

  test "catalogued Base App scopes have purpose copy in both locales" do
    targets = {
      "session_revoke_all" => "/identity/sessions",
      "withdrawal" => "/identity/withdrawal/new",
      "settings_email" => "/identity/emails",
      "settings_email_add" => "/identity/emails/new",
      "settings_telephone" => "/identity/telephones",
      "settings_telephone_add" => "/identity/telephones/new",
      "settings_passkey" => "/identity/passkeys",
      "settings_passkey_add" => "/identity/passkeys/new",
      "settings_mfa" => "/identity/mfa/challenge",
      "settings_secret_credential" => "/identity/secrets/new",
      "settings_secret_view" => "/identity/secrets",
      "settings_birthdate" => "/identity/birthdate",
      "settings_social_link" => "/identity/social/google",
      "settings_social_unlink" => "/identity/social/google",
      "settings_totp" => "/identity/totps",
      "settings_totp_add" => "/identity/totps/new",
      "avatar_transfer_request" => "/avatar_ownership_transfers",
      "avatar_transfer_accept" => "/avatar_ownership_transfers/example/accept",
      "avatar_transfer_cancel" => "/avatar_ownership_transfers/example/cancel",
      "oidc_authorization" => "/oauth/authorize",
    }

    assert_equal StepUpScopeCatalog::APP.keys.sort, targets.keys.sort

    headers = headers_for(@actor)
    targets.except("settings_secret_credential").each do |scope, return_target|
      %w(en ja).each do |locale|
        get(base_app_verification_path(return_target:, scope:, ri: "jp", lx: locale), headers:)

        assert_response :success
        generic = I18n.t("sign.app.verification.purpose.generic", locale:)
        %w(title description).each do |field|
          copy = inertia_props.fetch(field)

          assert_predicate copy, :present?, scope
          assert_not_equal generic.fetch(field.to_sym), copy, scope
        end
      end
    end
  end

  private

  def headers_for(actor)
    as_user_headers(actor, host: @host, select_available_app_persona: false)
  end
end

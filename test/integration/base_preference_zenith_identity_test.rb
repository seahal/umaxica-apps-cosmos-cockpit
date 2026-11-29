# frozen_string_literal: true

require "test_helper"
require_relative "../support/rp_cell_session_helper"

class BasePreferenceZenithIdentityTest < ActionDispatch::IntegrationTest
  include RpCellSessionHelper

  fixtures :clients, :operators, :client_totp_credentials, :operator_passkeys

  test "Base APP account preference writes resolve the verified Base cell subject in Zenith" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    actor = clients(:one)
    other_actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    ClientExternalIdentity.create!(
      client: actor, provider: "google", issuer: "https://accounts.google.com",
      subject: SecureRandom.uuid, audience: "client", verification_authority: "test",
      verified_at: Time.current, state: "active",
    )
    ClientExternalIdentity.create!(
      client: other_actor, provider: "apple", issuer: "https://appleid.apple.com",
      subject: SecureRandom.uuid, audience: "client", verification_authority: "test",
      verified_at: Time.current, state: "active",
    )
    host! host
    https!

    as_rp_cell("base-app-ww") do
      [
        base_app_sessions_path(ri: "jp"),
        base_app_identity_sessions_path(ri: "jp"),
        base_app_identity_mfa_challenge_path(ri: "jp"),
        base_app_identity_mfa_reset_path(ri: "jp"),
      ].each do |path|
        get path

        assert_response :redirect
      end

      headers = as_user_headers(actor, host:, select_available_app_persona: false)
      Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).each { |key, value| cookies[key] = value }
      get "/accounts", params: { ri: "jp" }

      assert_response :redirect
      assert_equal "/selector", URI.parse(response.location).path

      get base_app_identity_path(ri: "jp")

      assert_response :success
      assert_not_includes response.body, "/identity/social_identities"
      hub = JSON.parse(css_select("script[data-page='app']").sole.text)
      external_services = hub.dig("props", "sections").find { |section| section.key?("providers") }

      provider_links = [
        {
          "name" => "Google",
          "status_label" => I18n.t("base.shared.identity.social_identities.linked"),
          "href" => base_app_identity_social_path("google", ri: "jp"),
        },
        {
          "name" => "Apple",
          "status_label" => I18n.t("base.shared.identity.social_identities.unlinked"),
          "href" => base_app_identity_social_path("apple", ri: "jp"),
        },
      ]

      assert_equal provider_links, external_services.fetch("providers")
      assert_equal %w(/identity/social/google /identity/social/apple),
                   provider_links.map { |link| URI.parse(link.fetch("href")).path }

      account_security_paths = [
        base_app_identity_mfa_challenge_path(ri: "jp"),
        base_app_identity_mfa_reset_path(ri: "jp"),
      ]
      hub_paths = hub.dig("props", "sections").flat_map { |section| section.fetch("items", []) }.pluck("href")

      assert_empty account_security_paths - hub_paths

      cell = RpCellBinding.for_client("base-app-ww")
      issuer = rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id))
      credential = cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      current_rp_session = RpBaseAppSession.includes(op_session_binding: :identity_binding)
        .find_by!(public_id: credential)
      own_subject = current_rp_session.op_session_binding.identity_binding.subject
      seed_rp_cell_session(
        cell:, issuer:, subject: own_subject, sid: SecureRandom.uuid, absolute_expires_at: 1.hour.from_now,
      )
      seed_rp_cell_session(
        cell:, issuer:, subject: other_actor.public_id, sid: SecureRandom.uuid, absolute_expires_at: 1.hour.from_now,
      )
      seed_rp_cell_session(
        cell:, issuer:, subject: own_subject, sid: SecureRandom.uuid, absolute_expires_at: 1.minute.ago,
      )

      get base_app_sessions_path(ri: "jp")

      assert_response :success
      assert_equal [
        base_app_identity_sessions_path(ri: "jp"),
        base_app_identity_activities_path(ri: "jp"),
        base_app_identity_standing_path(ri: "jp"),
        base_app_dashboard_path(ri: "jp"),
      ], css_select("main a").pluck("href")
      assert_select "main form", count: 0
      get base_app_identity_sessions_path(ri: "jp")

      assert_response :success
      assert_includes response.headers.fetch("Cache-Control"), "no-store"
      assert_select "main li", count: 2
      assert_select "main li strong", text: I18n.t("base.shared.identity.sessions.current_session")
      get base_app_identity_mfa_challenge_path(ri: "jp")

      assert_response :success
      links = css_select("main a").map { |link| URI.parse(link["href"]) }
      verification = links.find { |uri| uri.path == base_app_verification_path }

      assert_equal(
        { "ri" => "jp", "return_target" => base_app_identity_mfa_challenge_path },
        URI.decode_www_form(verification.query).to_h,
      )

      get base_app_identity_mfa_reset_path(ri: "jp")

      assert_response :success
      assert_select "main p", text: I18n.t("sign.app.settings.mfa.show.reset_unavailable")
      assert_select "main form", count: 0

      get base_app_preference_path(ri: "jp")

      assert_response :success

      patch base_app_preference_region_path(ri: "jp"),
            params: { preference_region: { option_id: "US" }, actor_id: other_actor.id }

      assert_response :redirect
      assert_includes response.location, "/preference/region"

      browser_registry = PreferenceClassRegistry.fetch("App")
      account_registry = PreferenceClassRegistry.fetch("Client")
      notification_state_models = [
        browser_registry.fetch(:preference), browser_registry.fetch(:status), browser_registry.fetch(:cookie),
        browser_registry.fetch(:audit), browser_registry.fetch(:audit_event), browser_registry.fetch(:audit_level),
        *browser_registry.fetch(:option_classes).values, *browser_registry.fetch(:record_classes).values,
        AppPreferenceBrowserBinding, AppPreferenceConsentReceipt, AppPreferenceWebPush,
        account_registry.fetch(:preference), ClientPreferenceStatus,
        *account_registry.fetch(:option_classes).values, *account_registry.fetch(:record_classes).values,
        ClientEmail,
      ].uniq
      before_notification_state =
        notification_state_models.to_h do |model|
          [model.name, model.order(model.primary_key).pluck(*model.column_names)]
        end

      patch base_app_preference_notification_path(ri: "jp"),
            params: { preference_notification: { email: "daily", web_push: "enabled", unknown: "ignored" } }

      assert_response :see_other
      assert_redirected_to edit_base_app_preference_notification_path(ri: "jp")
      after_notification_state =
        notification_state_models.to_h do |model|
          [model.name, model.order(model.primary_key).pluck(*model.column_names)]
        end

      assert_equal before_notification_state, after_notification_state
    end

    token = cookies[PreferenceCookieName.anonymous_jwt]
    public_id = PreferenceToken.extract_public_id(PreferenceToken.decode(token, host:))
    browser_preference = AppPreference.find_by!(public_id:)

    assert_equal AppPreferenceRegionOption::US,
                 AppPreferenceRegion.find_by!(preference_id: browser_preference.id).option_id

    preference = ClientPreference.find_by!(client_id: actor.id)
    region = ClientPreferenceRegion.find_by!(preference_id: preference.id)

    assert_equal ClientPreferenceRegionOption::US, region.option_id
    assert_nil ClientPreference.find_by(client_id: other_actor.id)
  end

  test "Base ORG account preference writes resolve the verified Base cell subject in Zenith" do
    host = ENV.fetch("PUBLIC_BASE_STAFF_URL")
    actor = operators(:one)
    other_actor = Operator.create!(security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE)
    state = OperatorEntraIdentityState.find_or_create_by!(id: OperatorEntraIdentityState::ACTIVE)
    OperatorEntraIdentity.create!(
      operator_id: other_actor.id, entra_tenant_id: SecureRandom.uuid, entra_object_id: SecureRandom.uuid,
      identity_state: state,
    )
    host! host
    https!

    as_rp_cell("base-org-ww") do
      get base_org_identity_social_identities_path(ri: "jp")

      assert_response :redirect

      headers = as_staff_headers(actor, host:)
      Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).each { |key, value| cookies[key] = value }
      get base_org_identity_path(ri: "jp")

      assert_response :success
      assert_includes response.body, base_org_identity_social_identities_path(ri: "jp")

      get base_org_identity_social_identities_path(ri: "jp")

      assert_response :success
      org_social_page = JSON.parse(css_select("script[data-page='app']").sole.text)

      assert_equal "base/org/identity/social_identities/index", org_social_page.fetch("component")
      assert_equal base_org_identity_path(ri: "jp"), org_social_page.dig("props", "up_link", "href")
      assert_equal [
        { "name" => "Microsoft Entra ID", "status_label" => I18n.t("base.shared.identity.social_identities.unlinked") },
      ], org_social_page.dig("props", "providers")

      get base_org_preference_path(ri: "jp")

      assert_response :success

      patch base_org_preference_region_path(ri: "jp"),
            params: { preference_region: { option_id: "US" }, actor_id: other_actor.id }

      assert_response :redirect
      assert_includes response.location, "/preference/region"

      browser_registry = PreferenceClassRegistry.fetch("Org")
      account_registry = PreferenceClassRegistry.fetch("Operator")
      notification_state_models = [
        browser_registry.fetch(:preference), browser_registry.fetch(:status), browser_registry.fetch(:cookie),
        browser_registry.fetch(:audit), browser_registry.fetch(:audit_event), browser_registry.fetch(:audit_level),
        *browser_registry.fetch(:option_classes).values, *browser_registry.fetch(:record_classes).values,
        OrgPreferenceBrowserBinding, OrgPreferenceConsentReceipt, OrgPreferenceWebPush,
        account_registry.fetch(:preference), OperatorPreferenceStatus,
        *account_registry.fetch(:option_classes).values, *account_registry.fetch(:record_classes).values,
        OperatorEmail,
      ].uniq
      before_notification_state =
        notification_state_models.to_h do |model|
          [model.name, model.order(model.primary_key).pluck(*model.column_names)]
        end

      patch base_org_preference_notification_path(ri: "jp"),
            params: { preference_notification: { email: "daily", web_push: "enabled", unknown: "ignored" } }

      assert_response :see_other
      assert_redirected_to edit_base_org_preference_notification_path(ri: "jp")
      after_notification_state =
        notification_state_models.to_h do |model|
          [model.name, model.order(model.primary_key).pluck(*model.column_names)]
        end

      assert_equal before_notification_state, after_notification_state
    end

    token = cookies[PreferenceCookieName.anonymous_jwt]
    public_id = PreferenceToken.extract_public_id(PreferenceToken.decode(token, host:))
    browser_preference = OrgPreference.find_by!(public_id:)

    assert_equal OrgPreferenceRegionOption::US,
                 OrgPreferenceRegion.find_by!(preference_id: browser_preference.id).option_id

    preference = OperatorPreference.find_by!(operator_id: actor.id)
    region = OperatorPreferenceRegion.find_by!(preference_id: preference.id)

    assert_equal OperatorPreferenceRegionOption::US, region.option_id
    assert_nil OperatorPreference.find_by(operator_id: other_actor.id)
  end

  test "Base App explains the passkey prerequisite for switching to Advanced" do
    actor = clients(:one)
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! host
    https!

    as_rp_cell("base-app-ww") do
      headers = as_user_headers(actor, host:, select_available_app_persona: false)
      Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).each { |key, value| cookies[key] = value }
      path = base_app_identity_mfa_challenge_path(ri: "jp")
      prerequisite = I18n.t("sign.app.settings.mfa.show.advanced_requires_two_passkeys")
      unavailable = I18n.t("base.app.identity.mfa_mode_change_unavailable")

      4.times do |count|
        if count.positive?
          ClientPasskey.create!(
            user: actor, webauthn_id: SecureRandom.uuid, external_id: SecureRandom.uuid,
            public_key: "test-passkey-public-key", description: "Test passkey", status_id: ClientPasskeyStatus::ACTIVE,
          )
        end

        get path

        assert_response :success
        assert_select "main p", text: unavailable, count: 1
        assert_select "main p", text: prerequisite, count: (count < 2) ? 1 : 0
      end
    end
  end

  test "Base App signs out one or all other active local sessions after step-up" do
    actor = clients(:one)
    host! ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    https!

    as_rp_cell("base-app-ww") do
      cell = RpCellBinding.for_client("base-app-ww")
      issuer = rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id))
      now = RpBaseAppRecord.database_now
      current = seed_rp_cell_session(
        cell:, issuer:, subject: actor.public_id, sid: SecureRandom.uuid, absolute_expires_at: now + 1.hour,
      )
      other = seed_rp_cell_session(
        cell:, issuer:, subject: actor.public_id, sid: SecureRandom.uuid, absolute_expires_at: now + 1.hour,
      )
      selected = seed_rp_cell_session(
        cell:, issuer:, subject: actor.public_id, sid: SecureRandom.uuid, absolute_expires_at: now + 1.hour,
      )
      expired = seed_rp_cell_session(
        cell:, issuer:, subject: actor.public_id, sid: SecureRandom.uuid, absolute_expires_at: now - 1.minute,
      )
      unrelated = seed_rp_cell_session(
        cell:, issuer:, subject: clients(:two).public_id, sid: SecureRandom.uuid, absolute_expires_at: now + 1.hour,
      )
      refresh = RpBaseAppSessionRefreshToken.create!(
        rp_session: other, refresh_token: "test-local-refresh", refresh_expires_at: now + 1.hour,
      )
      current.update!(visa_status_valid_until: now + 300.seconds)
      cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = current.public_id
      path = base_app_other_sessions_path(ri: "jp")
      list_path = base_app_identity_sessions_path(ri: "jp")
      purpose = RpBaseAppSession::SIGN_OUT_REFERENCE_PURPOSE
      selected_path = sign_out_base_app_session_path(selected.signed_id(purpose:), ri: "jp")
      current_path = sign_out_base_app_session_path(current.signed_id(purpose:), ri: "jp")

      get list_path

      assert_select "form[action=?] input[name=_method][value=delete]", path
      assert_select "form[action=?] input[name=_method][value=delete]", selected_path
      assert_select "form[action=?]", current_path, count: 0
      assert_not_includes response.body, selected.public_id

      [selected_path, path].each do |protected_path|
        delete protected_path, headers: { "Sec-Fetch-Mode" => "cors", "Sec-Fetch-Dest" => "empty" }

        assert_response :unauthorized
        assert_equal "session_revoke_all", response.headers["X-Step-Up-Scope"]
        delete protected_path, headers: { "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document" }

        assert_redirected_to base_app_verification_path(
          ri: "jp", scope: "session_revoke_all",
          return_target: base_app_identity_sessions_path, cancel_target: base_app_identity_sessions_path,
        )
      end
      assert_nil selected.reload.revoked_at
      assert_nil other.reload.revoked_at

      state = RpStepUpState.create!(
        public_id: SecureRandom.alphanumeric(21), rp_session: current,
        state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
        nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
        pkce_verifier_ciphertext: "ciphertext:v1:test-value",
        issuer:, realm: "APP", client_id: cell.client_id, return_target: base_app_identity_sessions_path,
        initiating_generation: current.installed_generation,
        state_id: RpStepUpStateStatus::PENDING, expires_at: now + 15.minutes,
      )
      RpBaseAppSessionStepUpEvidence.create!(
        rp_session: current, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
        amr: ["passkey"], auth_time: now.to_i, id_token_jti_digest: SecureRandom.hex(32),
      )

      [
        current_path,
        sign_out_base_app_session_path(unrelated.signed_id(purpose:), ri: "jp"),
        sign_out_base_app_session_path(expired.signed_id(purpose:), ri: "jp"),
        sign_out_base_app_session_path("invalid-reference", ri: "jp"),
      ].each do |invalid_path|
        delete invalid_path

        assert_response :not_found
      end

      delete selected_path

      assert_redirected_to list_path
      assert_predicate selected.reload.revoked_at, :present?
      assert_nil other.reload.revoked_at

      delete selected_path

      assert_response :not_found

      delete path

      assert_response :see_other
      assert_redirected_to list_path
      revoked_at = other.reload.revoked_at

      assert_predicate revoked_at, :present?
      assert_not RpBaseAppSessionRefreshToken.exists?(refresh.id)
      assert_nil RpBaseAppOpSessionBinding.find(other.op_session_binding_id).revoked_at
      assert_nil current.reload.revoked_at
      assert_nil unrelated.reload.revoked_at
      assert_nil expired.reload.revoked_at

      delete path

      assert_redirected_to list_path
      assert_equal revoked_at, other.reload.revoked_at

      get list_path

      assert_response :success
      assert_select "form[action=?]", path, count: 0
    end
  end

  test "Base App validates trimmed passkey names and audits only changes" do
    actor = clients(:one)
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! host
    https!

    as_rp_cell("base-app-ww") do
      client = OidcClientRegistry.find!("base-app-ww")
      issuer = rp_test_issuer_for(client)
      session = seed_rp_cell_session(
        cell: RpCellBinding.for_client(client.client_id), issuer:, subject: actor.public_id,
        sid: SecureRandom.uuid, absolute_expires_at: 1.hour.from_now,
      )
      session.update!(visa_status_valid_until: RpBaseAppRecord.database_now + 300.seconds)
      cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = session.public_id
      passkey = ClientPasskey.create!(
        user: actor, webauthn_id: SecureRandom.uuid, public_key: "test-passkey-public-key",
        description: "Original name", status_id: ClientPasskeyStatus::ACTIVE,
      )
      path = base_app_identity_passkey_path(passkey.public_id, ri: "jp")
      now = RpBaseAppRecord.database_now
      state = RpStepUpState.create!(
        public_id: SecureRandom.alphanumeric(21), rp_session: session,
        state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
        nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
        pkce_verifier_ciphertext: "ciphertext:v1:test-value",
        issuer:, realm: "APP", client_id: "base-app-ww",
        return_target: edit_base_app_identity_passkey_path(passkey.public_id),
        initiating_generation: session.installed_generation,
        state_id: RpStepUpStateStatus::PENDING, expires_at: now + 15.minutes,
      )
      RpBaseAppSessionStepUpEvidence.create!(
        rp_session: session, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
        amr: ["passkey"], auth_time: now.to_i, id_token_jti_digest: SecureRandom.hex(32),
      )

      ["a" * 31, "a" * 32].each do |name|
        assert_difference("ClientPasskeyAuditOutbox.count", 1) do
          patch(path, params: { credential: { name: " #{name} " } })
        end

        assert_redirected_to path
        assert_equal name, passkey.reload.description
      end

      assert_no_difference("ClientPasskeyAuditOutbox.count") do
        patch(path, params: { credential: { name: "a" * 32 } })

        assert_redirected_to path

        ["", " ", "a" * 33].each do |name|
          patch(path, params: { credential: { name: } })

          assert_response :unprocessable_content
        end
      end

      assert_equal "a" * 32, passkey.reload.description
    end
  end

  test "Base App updates owned credential metadata only with current step-up" do
    actor = clients(:one)
    credential = client_totp_credentials(:one)
    other_credential = client_totp_credentials(:two)
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! host
    https!

    as_rp_cell("base-app-ww") do
      client = OidcClientRegistry.find!("base-app-ww")
      issuer = rp_test_issuer_for(client)
      session = seed_rp_cell_session(
        cell: RpCellBinding.for_client(client.client_id), issuer:, subject: actor.public_id,
        sid: SecureRandom.uuid, absolute_expires_at: 1.hour.from_now,
      )
      session.update!(visa_status_valid_until: RpBaseAppRecord.database_now + 300.seconds)
      cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = session.public_id
      path = base_app_identity_totp_path(credential.public_id, ri: "jp")
      edit_path = edit_base_app_identity_totp_path(credential.public_id, ri: "jp")

      patch path, params: { credential: { name: "Before step-up" } }

      assert_redirected_to edit_path
      assert_not_equal "Before step-up", credential.reload.title

      now = RpBaseAppRecord.database_now
      state = RpStepUpState.create!(
        public_id: SecureRandom.alphanumeric(21), rp_session: session,
        state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
        nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
        pkce_verifier_ciphertext: "ciphertext:v1:test-value",
        issuer:, realm: "APP", client_id: "base-app-ww",
        return_target: edit_base_app_identity_totp_path(credential.public_id),
        initiating_generation: session.installed_generation,
        state_id: RpStepUpStateStatus::PENDING, expires_at: now + 15.minutes,
      )
      RpBaseAppSessionStepUpEvidence.create!(
        rp_session: session, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
        amr: ["passkey"], auth_time: now.to_i, id_token_jti_digest: SecureRandom.hex(32),
      )

      get edit_path

      assert_response :success
      totp_edit_page = JSON.parse(css_select("script[data-page='app']").sole.text)

      assert_equal "base/app/identity/totps/edit", totp_edit_page.fetch("component")
      assert_equal path, totp_edit_page.dig("props", "form", "action")

      [31, 32].each do |length|
        name = "a" * length
        patch path, params: { credential: { name: } }

        assert_redirected_to path
        assert_equal name, credential.reload.title
      end

      patch path, params: { credential: { name: "a" * 33 } }

      assert_response :unprocessable_content
      assert_equal "a" * 32, credential.reload.title

      patch path, params: { credential: { name: "" } }

      assert_redirected_to path
      assert_equal "", credential.reload.title

      patch path, params: { credential: { name: [] } }

      assert_response :bad_request

      other_path = base_app_identity_totp_path(other_credential.public_id, ri: "jp")
      patch other_path, params: { credential: { name: "Cross-account" } }

      assert_response :not_found
      assert_not_equal "Cross-account", other_credential.reload.title

      passkey = ClientPasskey.create!(
        user: actor, webauthn_id: SecureRandom.uuid, external_id: SecureRandom.uuid,
        public_key: "test-passkey-public-key", description: "Original name", status_id: ClientPasskeyStatus::ACTIVE,
      )
      passkey_path = base_app_identity_passkey_path(passkey.public_id, ri: "jp")
      get edit_base_app_identity_passkey_path(passkey.public_id, ri: "jp")

      assert_response :success
      passkey_edit_page = JSON.parse(css_select("script[data-page='app']").sole.text)

      assert_equal "base/app/identity/passkeys/edit", passkey_edit_page.fetch("component")
      assert_equal passkey_path, passkey_edit_page.dig("props", "form", "action")

      assert_difference("ClientPasskeyAuditOutbox.count", 1) do
        Prosopite.scan do
          patch(passkey_path, params: { credential: { name: "Renamed passkey", public_key: "Ignored" } })
        end
      end

      assert_redirected_to passkey_path
      assert_equal "Renamed passkey", passkey.reload.description
      assert_equal "test-passkey-public-key", passkey.public_key

      email = ClientEmail.create!(
        user: actor, address: "metadata-preferences@example.test", confirm_policy: "1",
        user_email_status_id: ClientEmailStatus::VERIFIED, promotional: true, notifiable: true,
      )
      email_path = base_app_identity_email_path(email.public_id, ri: "jp")
      get edit_base_app_identity_email_path(email.public_id, ri: "jp")

      assert_response :success
      app_email_pref_page = JSON.parse(css_select("script[data-page='app']").sole.text)

      assert_equal "base/app/identity/emails/preferences", app_email_pref_page.fetch("component")
      assert_equal email_path, app_email_pref_page.dig("props", "form", "action")
      assert app_email_pref_page.dig("props", "editable")

      assert_difference("ClientContactAuditOutbox.count", 1) do
        patch email_path, params: { email: { promotional: "0", notifiable: "1", address: "ignored@example.test" } }
      end

      assert_redirected_to base_app_identity_emails_path(ri: "jp")
      assert_not email.reload.promotional
      assert email.notifiable
      assert_equal "metadata-preferences@example.test", email.address
    end
  end

  test "Base Org updates operator email preferences and Passkey names with current step-up" do
    actor = operators(:one)
    passkey = actor.staff_passkeys.active.first!
    email = OperatorEmail.create!(
      staff: actor, address: "org-metadata-preferences@example.test", confirm_policy: "1",
      staff_email_status_id: OperatorEmailStatus::VERIFIED, promotional: true, notifiable: true,
    )
    host! ENV.fetch("PUBLIC_BASE_STAFF_URL")
    https!

    as_rp_cell("base-org-ww") do
      client = OidcClientRegistry.find!("base-org-ww")
      issuer = rp_test_issuer_for(client)
      session = seed_rp_cell_session(
        cell: RpCellBinding.for_client(client.client_id), issuer:, subject: actor.public_id,
        sid: SecureRandom.uuid, absolute_expires_at: 1.hour.from_now,
      )
      now = RpBaseOrgRecord.database_now
      session.update!(visa_status_valid_until: now + 300.seconds)
      cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = session.public_id
      edit_path = edit_base_org_identity_passkey_path(passkey.external_id)
      state = RpBaseOrgStepUpState.create!(
        public_id: SecureRandom.alphanumeric(21), rp_session: session,
        state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
        nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
        pkce_verifier_ciphertext: "ciphertext:v1:test-value",
        issuer:, realm: "ORG", client_id: "base-org-ww",
        return_target: edit_path, initiating_generation: session.installed_generation,
        state_id: RpBaseOrgStepUpStateStatus::PENDING, expires_at: now + 15.minutes,
      )
      RpBaseOrgSessionStepUpEvidence.create!(
        rp_session: session, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
        amr: ["passkey"], auth_time: now.to_i, id_token_jti_digest: SecureRandom.hex(32),
      )

      passkey_path = base_org_identity_passkey_path(passkey.external_id, ri: "jp")
      assert_difference("OperatorPasskeyAuditOutbox.count", 1) do
        patch passkey_path, params: { credential: { name: "Operator passkey" } }
      end

      assert_redirected_to passkey_path
      assert_equal "Operator passkey", passkey.reload.description

      email_path = base_org_identity_email_path(email.public_id, ri: "jp")
      get edit_base_org_identity_email_path(email.public_id, ri: "jp")

      assert_response :success
      org_email_pref_page = JSON.parse(css_select("script[data-page='app']").sole.text)

      assert_equal "base/org/identity/emails/preferences", org_email_pref_page.fetch("component")
      assert_equal email_path, org_email_pref_page.dig("props", "form", "action")
      assert org_email_pref_page.dig("props", "editable")

      patch email_path, params: { email: { notifiable: "0" } }

      assert_redirected_to base_org_identity_emails_path(ri: "jp")
      assert_not email.reload.notifiable
      assert email.promotional
    end
  end

  test "Base APP reset retires both Preference rows, issues shared cookies, and clears the binding cookie" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    actor = clients(:one)
    host! host
    https!

    as_rp_cell("base-app-ww") do
      headers = as_user_headers(actor, host:, select_available_app_persona: false)
      Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).each { |key, value| cookies[key] = value }
      get base_app_preference_path(ri: "jp")

      assert_response :success

      patch base_app_preference_theme_path(ri: "jp"), params: { preference_theme: { option_id: "dr" } },
                                                      headers: headers

      assert_response :redirect
      old_token = cookies[PreferenceCookieName.anonymous_jwt]
      old_claims = PreferenceToken.decode(old_token, host:, jwt_issuer_id: "preference_app")
      old_anonymous = AppPreference.find_by!(public_id: old_claims.fetch("sub"))
      account_preference = ClientPreference.find_by!(client_id: actor.id)
      cookies[PreferenceBrowserBinding::COOKIE_NAME] = PreferenceBrowserBinding.mint_value

      delete base_app_preference_customization_path(ri: "jp"), params: { confirm_reset: "1" }

      assert_response :see_other
      new_token = cookies[PreferenceCookieName.anonymous_jwt]
      new_claims = PreferenceToken.decode(new_token, host:, jwt_issuer_id: "preference_app")
      new_anonymous = AppPreference.find_by!(public_id: new_claims.fetch("sub"))

      assert AppPreferenceChronicle.exists?(
        subject_type: "AppPreference", subject_id: old_anonymous.id.to_s,
        event_id: AppPreferenceChronicleEvent::RESET_BY_USER_DECISION,
      )
      assert AppPreferenceChronicle.exists?(
        subject_type: "AppPreference", subject_id: new_anonymous.id.to_s,
        event_id: AppPreferenceChronicleEvent::CREATE_NEW_PREFERENCE_TOKEN,
      )
      cookie_headers = Array(response.headers["Set-Cookie"]).flat_map { |header| header.split("\n") }

      assert_not_equal old_anonymous.id, new_anonymous.id
      assert_equal AppPreferenceStatus::RETIRED, old_anonymous.reload.status_id
      assert_equal AppPreferenceStatus::ACTIVE, new_anonymous.status_id
      assert_equal ClientPreferenceStatus::RETIRED, account_preference.reload.status_id
      [PreferenceCookieName.anonymous_jwt, PreferenceIoKeys::Cookies::LANGUAGE,
       PreferenceCookieName.anonymous_experience,].each do |name|
        assert cookie_headers.any? { |header| header.start_with?("#{name}=") }, "Missing cookie header for #{name}"
      end
      binding_header =
        cookie_headers.find do |header|
          header.start_with?("#{PreferenceBrowserBinding::COOKIE_NAME}=")
        end

      assert_not_nil binding_header
      assert_operator Time.httpdate(binding_header.match(/expires=([^;]+)/i)[1]), :<, Time.current
      assert_no_match(/\bdomain=/i, binding_header)
      assert_empty cookies[PreferenceBrowserBinding::COOKIE_NAME].to_s
      assert_equal AppPreferenceThemeOption::SYSTEM,
                   AppPreferenceTheme.find_by!(preference_id: new_anonymous.id).option_id
    end
  end

  test "Base ORG reset retires both Preference rows, issues shared cookies, and clears the binding cookie" do
    host = ENV.fetch("PUBLIC_BASE_STAFF_URL")
    actor = operators(:one)
    host! host
    https!

    as_rp_cell("base-org-ww") do
      headers = as_staff_headers(actor, host:)
      Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).each { |key, value| cookies[key] = value }
      get base_org_preference_path(ri: "jp")

      assert_response :success

      patch base_org_preference_theme_path(ri: "jp"), params: { preference_theme: { option_id: "dr" } },
                                                      headers: headers

      assert_response :redirect
      old_token = cookies[PreferenceCookieName.anonymous_jwt]
      old_claims = PreferenceToken.decode(old_token, host:, jwt_issuer_id: "preference_org")
      old_anonymous = OrgPreference.find_by!(public_id: old_claims.fetch("sub"))
      account_preference = OperatorPreference.find_by!(operator_id: actor.id)
      cookies[PreferenceBrowserBinding::COOKIE_NAME] = PreferenceBrowserBinding.mint_value

      delete base_org_preference_customization_path(ri: "jp"), params: { confirm_reset: "1" }

      assert_response :see_other
      new_token = cookies[PreferenceCookieName.anonymous_jwt]
      new_claims = PreferenceToken.decode(new_token, host:, jwt_issuer_id: "preference_org")
      new_anonymous = OrgPreference.find_by!(public_id: new_claims.fetch("sub"))

      assert OrgPreferenceChronicle.exists?(
        subject_type: "OrgPreference", subject_id: old_anonymous.id.to_s,
        event_id: OrgPreferenceChronicleEvent::RESET_BY_USER_DECISION,
      )
      assert OrgPreferenceChronicle.exists?(
        subject_type: "OrgPreference", subject_id: new_anonymous.id.to_s,
        event_id: OrgPreferenceChronicleEvent::CREATE_NEW_PREFERENCE_TOKEN,
      )
      cookie_headers = Array(response.headers["Set-Cookie"]).flat_map { |header| header.split("\n") }

      assert_not_equal old_anonymous.id, new_anonymous.id
      assert_equal OrgPreferenceStatus::RETIRED, old_anonymous.reload.status_id
      assert_equal OrgPreferenceStatus::ACTIVE, new_anonymous.status_id
      assert_equal OperatorPreferenceStatus::RETIRED, account_preference.reload.status_id
      [PreferenceCookieName.anonymous_jwt, PreferenceIoKeys::Cookies::LANGUAGE,
       PreferenceCookieName.anonymous_experience,].each do |name|
        assert cookie_headers.any? { |header| header.start_with?("#{name}=") }, "Missing cookie header for #{name}"
      end
      binding_header =
        cookie_headers.find do |header|
          header.start_with?("#{PreferenceBrowserBinding::COOKIE_NAME}=")
        end

      assert_not_nil binding_header
      assert_operator Time.httpdate(binding_header.match(/expires=([^;]+)/i)[1]), :<, Time.current
      assert_no_match(/\bdomain=/i, binding_header)
      assert_empty cookies[PreferenceBrowserBinding::COOKIE_NAME].to_s
      assert_equal OrgPreferenceThemeOption::SYSTEM,
                   OrgPreferenceTheme.find_by!(preference_id: new_anonymous.id).option_id
    end
  end
end

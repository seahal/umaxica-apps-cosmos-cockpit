# frozen_string_literal: true

require "test_helper"

class Base::App::Identity::PasskeysControllerTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  setup do
    @host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! @host
    @client = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    @passkey = ClientPasskey.create!(
      user: @client,
      webauthn_id: SecureRandom.urlsafe_base64(32),
      public_key: "test-public-key",
      description: "Primary browser passkey",
    )
    @headers = as_user_headers(@client, host: @host)
  end

  test "passkey inventory links to App enrollment with the current region" do
    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        get base_app_identity_passkeys_path(ri: "jp"), headers: @headers
      end
    end

    assert_response :success
    assert_equal new_base_app_identity_passkey_enrollment_path(ri: "jp"), inertia_props.dig("add_link", "href")
    assert_equal [@passkey.public_id], inertia_props.fetch("rows").pluck("key")
  end

  test "passkey details refuse without locally supported step-up evidence" do
    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        get base_app_identity_passkey_url(@passkey.public_id, ri: "jp", host: @host), headers: @headers
      end
    end

    assert_response :unauthorized
    assert_includes response.headers.fetch("WWW-Authenticate"), "insufficient_user_authentication"
    assert_not_includes response.body, @passkey.description
  end

  test "rename trims input, enforces the 32 character boundary, and audits only saved changes" do
    cookie_name = OidcRpBrowserCredentialContract::SESSION_COOKIE
    cookie = @headers.fetch("Cookie").split("; ").find { |pair| pair.start_with?("#{cookie_name}=") }
    session_ref = Rack::Utils.unescape(cookie.split("=", 2).last)
    RpBaseAppRecord.connected_to(role: :writing) do
      rp_session = RpBaseAppSession.find_by!(public_id: session_ref)
      anchor = RpBaseAppOpSessionBinding.find(rp_session.op_session_binding_id)
      now = RpBaseAppRecord.database_now
      state = RpStepUpState.create!(
        public_id: PublicId.generate, rp_session:,
        state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
        nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
        pkce_verifier_ciphertext: "ciphertext:v1:passkey-rename", issuer: anchor.issuer, realm: "APP",
        client_id: anchor.client_id, return_target: "/identity/passkeys", initiating_generation: 0,
        state_id: RpStepUpStateStatus::PENDING, expires_at: now + 10.minutes,
      )
      RpBaseAppSessionStepUpEvidence.create!(
        rp_session:, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
        amr: ["passkey"], auth_time: now.to_i, id_token_jti_digest: SecureRandom.hex(32),
      )
    end
    path = base_app_identity_passkey_path(@passkey.public_id, ri: "jp")
    audits = ClientPasskeyAuditOutbox.where(
      external_id: @passkey.external_id, event_type: "passkey.description_changed",
    )
    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        [31, 32, 32, 33, 0].each_with_index do |length, index|
          name = "鍵" * length
          patch path, params: { credential: { name: " #{name} " } }, headers: @headers

          if length.between?(1, 32)
            assert_redirected_to path, status: :see_other
          else
            assert_response :unprocessable_content
          end

          assert_equal "鍵" * [31 + index, 32].min, @passkey.reload.description
          assert_equal [index + 1, 2].min, AppZenithRecord.connected_to(role: :writing) { audits.count }
        end
      end
    end
  end

  test "enrollment offers bootstrap registration to an account that never held a verification method" do
    first_contact = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    path = new_base_app_identity_passkey_enrollment_path(ri: "jp")
    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        get path, headers: as_user_headers(first_contact, host: @host)
      end
    end

    notice = I18n.t("auth.step_up.recovery_required", locale: :ja)

    assert_response :success
    assert_equal "/identity/passkey/enrollment/new?ri=jp", path
    assert_select "form[action=?]", "/identity/passkey/enrollment?ri=jp"
    assert_not_includes response.body, notice
  end

  test "enrollment refuses bootstrap when only an unusable credential remains in history" do
    lapsed = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    ClientTotpCredential.create_for_user!(
      user: lapsed,
      user_identity_totp_credential_status_id: ClientTotpCredentialStatus::REVOKED,
      title: "Revoked authenticator",
      private_key: ROTP::Base32.random_base32,
    )
    path = new_base_app_identity_passkey_enrollment_path(ri: "jp")
    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        get path, headers: as_user_headers(lapsed, host: @host)
      end
    end

    notice = I18n.t("auth.step_up.recovery_required", locale: :ja)

    assert_response :unprocessable_content
    assert_select "[role=alert]", text: notice
    assert_select "a[href=?]", base_app_identity_mfa_reset_path(ri: "jp"), count: 0
    assert_select "form", count: 0
  end

  test "browser enrollment starts step-up with enrollment as the return target" do
    ClientTotpCredential.create_for_user!(
      user: @client,
      user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
      title: "Authenticator",
      private_key: ROTP::Base32.random_base32,
    )
    path = new_base_app_identity_passkey_enrollment_path(ri: "jp")
    navigation = @headers.merge("Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document")
    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        get path, headers: navigation
      end
    end

    verification_path = base_app_verification_path(
      return_target: URI.parse(path).path, ri: "jp", scope: "settings_passkey_add",
    )

    assert_redirected_to verification_path, status: :see_other
  end

  test "passkey deletion without step-up challenges without deleting" do
    path = base_app_identity_passkey_path(@passkey.public_id, ri: "jp")
    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        assert_no_difference ["ClientPasskey.count", "ClientPasskeyAuditOutbox.count"] do
          delete path, headers: @headers
        end
      end
    end

    assert_response :unauthorized
    assert_equal "settings_passkey", response.headers["X-Step-Up-Scope"]
  end

  test "another App client's passkey is not found on detail or mutation routes" do
    other = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    passkey = other.client_passkeys.create!(webauthn_id: SecureRandom.uuid, public_key: "other-client-key")
    path = base_app_identity_passkey_path(passkey.public_id, ri: "jp")
    edit_path = edit_base_app_identity_passkey_path(passkey.public_id, ri: "jp")
    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        get path, headers: @headers

        assert_response :not_found

        get edit_path, headers: @headers

        assert_response :not_found

        patch path, params: { credential: { name: "Foreign edit" } }, headers: @headers

        assert_response :not_found

        delete path, headers: @headers

        assert_response :not_found
      end
    end

    assert_not_equal "Foreign edit", passkey.reload.description
    assert_not ClientPasskeyAuditOutbox.exists?(external_id: passkey.external_id)
  end

  test "enrollment form POST without step-up challenges without creating an attempt" do
    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        assert_no_difference "RpPasskeyEnrollment.count" do
          post base_app_identity_passkey_enrollment_path(ri: "jp"),
               headers: @headers.merge("Accept" => "application/json")
        end
      end
    end

    assert_response :unauthorized
    assert_equal "settings_passkey_add", response.headers["X-Step-Up-Scope"]
    assert_equal "same-origin", response.headers["Referrer-Policy"]
  end

  test "enrollment completion GET after a cancelled registration returns to the passkey list" do
    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        assert_no_difference ["ClientPasskey.count", "ClientPasskeyAuditOutbox.count"] do
          get base_app_identity_passkey_enrollment_completion_path(ri: "jp"),
              params: { error: "access_denied" }, headers: @headers
        end
      end
    end

    assert_response :see_other
    assert_redirected_to base_app_identity_passkeys_path(ri: "jp")
    assert_equal "private, no-store", response.headers["Cache-Control"]
  end

  test "enrollment completion GET rejects an unknown error code and a missing result reference" do
    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        get base_app_identity_passkey_enrollment_completion_path(ri: "jp"),
            params: { error: "server_error" }, headers: @headers

        assert_response :bad_request

        get base_app_identity_passkey_enrollment_completion_path(ri: "jp"), headers: @headers

        assert_response :bad_request
      end
    end
  end

  test "enrollment completion GET renders a POST form without registering a passkey" do
    reference = SecureRandom.hex(32)
    path = base_app_identity_passkey_enrollment_completion_path(ri: "jp")

    assert_equal "/identity/passkey/enrollment/completion?ri=jp", path
    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        assert_no_difference ["ClientPasskey.count", "ClientPasskeyAuditOutbox.count"] do
          get path, params: { result_ref: reference }, headers: @headers
        end
      end
    end

    assert_response :success
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_equal "same-origin", response.headers["Referrer-Policy"]
    assert_select "form[action=?][method=post]", path do
      assert_select "input[name=result_ref][value=?]", reference
    end
  end

  test "an authenticated App session cannot complete an enrollment without the initiating browser binding" do
    cookie_name = OidcRpBrowserCredentialContract::SESSION_COOKIE
    cookie = @headers.fetch("Cookie").split("; ").find { |pair| pair.start_with?("#{cookie_name}=") }
    session_ref = Rack::Utils.unescape(cookie.split("=", 2).last)
    rp_session = RpBaseAppRecord.connected_to(role: :writing) { RpBaseAppSession.find_by!(public_id: session_ref) }
    reference = SecureRandom.hex(32)
    enrollment = RpPasskeyEnrollment.create!(
      rp_session:, public_id: PublicId.generate, client_ref: @client.public_id,
      attempt_digest: SecureRandom.hex(32), browser_digest: SecureRandom.hex(32),
      status: "candidate_received", expires_at: RpBaseAppRecord.database_now + 5.minutes,
    )
    RpPasskeyEnrollmentCandidate.create!(
      enrollment:, candidate_digest: SecureRandom.hex(32), result_digest: Digest::SHA256.hexdigest(reference),
      credential: { "cid" => SecureRandom.urlsafe_base64(32) },
    )

    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        assert_no_difference ["ClientPasskey.count", "ClientPasskeyAuditOutbox.count"] do
          post base_app_identity_passkey_enrollment_completion_path(ri: "jp"),
               params: { result_ref: reference }, headers: @headers
        end
      end
    end

    assert_response :forbidden
    assert_equal "candidate_received", enrollment.reload.status
  end
end

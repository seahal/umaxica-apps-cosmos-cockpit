# frozen_string_literal: true

require "test_helper"

class Base::App::FirstMethodEnrollmentsTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  setup do
    @host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! @host
    https!
    @client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    @headers = as_user_headers(@client, host: @host, select_available_app_persona: false)
  end

  test "first email and TOTP start with a read-only form and an explicit submission to the matching Access ceremony" do
    %w(email totp).each do |kind|
      assert_no_difference "ClientFirstMethodEnrollment.count" do
        get new_enrollment_path(kind), headers: @headers
      end
      assert_response :success
      assert_select "form[action=?]", enrollment_path(kind)
      assert_equal "same-origin", response.headers["Referrer-Policy"]

      assert_difference "ClientFirstMethodEnrollment.count", 1 do
        post enrollment_path(kind), headers: @headers.merge("Accept" => "application/json")
      end
      assert_response :success
      location = URI.parse(response.parsed_body.fetch("location"))

      assert_equal URI.parse(ClientRegistrationPeerValue.auth_origin).host, location.host
      assert_equal "/verification/registration/#{kind}/new", location.path
      assert_match(/\A[A-Za-z0-9_-]{43}\z/, Rack::Utils.parse_query(location.query).fetch("attempt_ref"))
    end
  end

  test "retired first_enrollments routes are not served" do
    get "/identity/first_enrollments/totp/admission/new", headers: @headers

    assert_response :not_found
  end

  test "a cancelled Access registration returns without completing an enrollment" do
    get base_app_identity_email_enrollment_completion_path(error: "access_denied", ri: "jp"), headers: @headers

    assert_redirected_to base_app_identity_emails_path(ri: "jp"), status: :see_other

    get base_app_identity_totp_enrollment_completion_path(error: "access_denied", ri: "jp"), headers: @headers

    assert_redirected_to base_app_identity_totps_path(ri: "jp"), status: :see_other
  end

  test "a completion return without a result reference or a cancellation is refused" do
    get base_app_identity_totp_enrollment_completion_path(error: "server_error", ri: "jp"), headers: @headers

    assert_response :bad_request
  end

  test "first-method mutations reject callers without an authenticated App session" do
    paths = %w(email totp).flat_map { |kind| [enrollment_path(kind), completion_path(kind)] }

    assert_no_difference ["ClientFirstMethodEnrollment.count", "ClientEmail.count", "ClientTotpCredential.count"] do
      paths.each do |path|
        post path

        assert_response :unauthorized
      end
    end
  end

  test "Advanced mode cannot directly start a first email or TOTP enrollment" do
    @client.update!(security_mode_id: SecurityModeConfigurable::ADVANCED)
    assert_no_difference "ClientFirstMethodEnrollment.count" do
      %w(email totp).each do |kind|
        post enrollment_path(kind), headers: @headers

        assert_response :unprocessable_content
      end
    end
  end

  test "released email history excludes first registration after removal of the contact row" do
    ClientContactAuditOutbox.record!(
      contact_kind: "email", event_name: "released", actor_ref: @client.public_id, owner_ref: @client.public_id,
      contact_ref: PublicId.generate, operation_ref: PublicId.generate,
    )

    get base_app_verification_path(return_target: "/identity/social/google", ri: "jp"), headers: @headers

    assert_response :success
    assert_empty inertia_props.dig("unavailable", "registrations")
    assert_no_difference "ClientFirstMethodEnrollment.count" do
      post enrollment_path("totp"), headers: @headers
    end
    assert_response :unprocessable_content
  end

  test "a caller with no Step-Up method cannot open or submit telephone addition" do
    paths = [
      new_base_app_identity_telephone_path(ri: "jp"),
      new_base_app_identity_telephone_enrollment_path(ri: "jp"),
      base_app_identity_telephone_enrollment_path(ri: "jp"),
    ]

    assert_no_difference "ClientFirstMethodEnrollment.count" do
      get paths[0], headers: @headers

      assert_redirected_to paths[1], status: :see_other
      follow_redirect!(headers: @headers)

      assert_response :unprocessable_content
      assert_select "[role=alert]", text: I18n.t("auth.step_up.no_available_methods")
      assert_select "a[href=?]", base_app_identity_mfa_reset_path(ri: "jp"), count: 0
      assert_select "form", count: 0

      get paths[1], headers: @headers

      assert_response :unprocessable_content
      assert_select "form", count: 0

      post paths[2], headers: @headers

      assert_response :unprocessable_content
    end
  end

  test "an existing Step-Up method issues telephone addition only after Step-Up" do
    ClientTotpCredential.create_for_user!(
      user: @client, private_key: ROTP::Base32.random_base32,
      user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
    )
    new_path = new_base_app_identity_telephone_enrollment_path(ri: "jp")
    create_path = base_app_identity_telephone_enrollment_path(ri: "jp")

    assert_no_difference "ClientFirstMethodEnrollment.count" do
      get new_path, headers: @headers

      assert_response :unauthorized
      assert_equal I18n.t("auth.step_up.challenge.description"), response.body
    end

    install_current_telephone_evidence(return_target: "/identity/telephone/enrollment/new")

    get new_path, headers: @headers

    assert_response :success
    assert_select "form[action=?]", create_path

    assert_difference "ClientFirstMethodEnrollment.count", 1 do
      post create_path, headers: @headers.merge("Accept" => "application/json")
    end
    assert_response :success
    location = URI.parse(response.parsed_body.fetch("location"))
    query = Rack::Utils.parse_query(location.query)

    assert_equal "/verification/registration/telephone/new", location.path
    assert_equal "addition", query.fetch("flow")
    assert_equal "addition", ClientFirstMethodEnrollment.sole.purpose
  end

  test "a Secret sign-in cannot bootstrap a first authenticator" do
    session = browser_rp_session_for(@client, client_id: "base-app-ww", host: @host, session_public_id: nil)
    RpBaseAppSessionAuthenticationEvidence.find_by!(rp_session: session).update!(amr: ["secret"])

    get base_app_verification_path(return_target: "/identity/social/google", ri: "jp"), headers: @headers

    assert_response :success
    assert_empty inertia_props.dig("unavailable", "registrations")
    assert_no_difference "ClientFirstMethodEnrollment.count" do
      post enrollment_path("email"), headers: @headers
    end
    assert_response :unprocessable_content
  end

  private

  def new_enrollment_path(kind)
    if kind == "email"
      new_base_app_identity_email_enrollment_path(ri: "jp")
    else
      new_base_app_identity_totp_enrollment_path(ri: "jp")
    end
  end

  def enrollment_path(kind)
    if kind == "email"
      base_app_identity_email_enrollment_path(ri: "jp")
    else
      base_app_identity_totp_enrollment_path(ri: "jp")
    end
  end

  def install_current_telephone_evidence(return_target:)
    cookies = Rack::Utils.parse_cookies_header(@headers.fetch("Cookie"))
    session = RpBaseAppSession.includes(:op_session_binding).find_by!(
      public_id: cookies.fetch(OidcRpBrowserCredentialContract::SESSION_COOKIE),
    )
    now = RpBaseAppRecord.database_now
    state = RpStepUpState.create!(
      public_id: PublicId.generate, rp_session: session,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:telephone-addition",
      issuer: session.op_session_binding.issuer, realm: "APP", client_id: "base-app-ww", return_target:,
      initiating_generation: session.installed_generation,
      state_id: RpStepUpStateStatus::PENDING, expires_at: now + 5.minutes,
    )
    RpBaseAppSessionStepUpEvidence.create!(
      rp_session: session, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["totp"], auth_time: now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
  end

  def completion_path(kind)
    if kind == "email"
      base_app_identity_email_enrollment_completion_path(ri: "jp")
    else
      base_app_identity_totp_enrollment_completion_path(ri: "jp")
    end
  end
end

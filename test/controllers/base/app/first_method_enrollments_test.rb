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
      params = { kind:, ri: "jp" }
      assert_no_difference "ClientFirstMethodEnrollment.count" do
        get new_base_app_identity_first_enrollment_admission_path(**params), headers: @headers
      end
      assert_response :success
      assert_select "form[action=?]", base_app_identity_first_enrollment_admission_path(**params)
      assert_equal "no-referrer", response.headers["Referrer-Policy"]

      assert_difference "ClientFirstMethodEnrollment.count", 1 do
        post base_app_identity_first_enrollment_admission_path(**params),
             headers: @headers.merge("Accept" => "application/json")
      end
      assert_response :success
      location = URI.parse(response.parsed_body.fetch("location"))

      assert_equal URI.parse(ClientRegistrationPeerValue.auth_origin).host, location.host
      assert_equal "/verification/registration/#{kind}/new", location.path
      assert_match(/\A[A-Za-z0-9_-]{43}\z/, Rack::Utils.parse_query(location.query).fetch("attempt_ref"))
    end
  end

  test "a cancelled Access registration returns to identity without completing an enrollment" do
    %w(email totp).each do |kind|
      get base_app_identity_first_enrollment_completion_path(kind:, error: "access_denied", ri: "jp"), headers: @headers

      assert_redirected_to base_app_identity_path(ri: "jp"), status: :see_other
    end
  end

  test "a completion return without a result reference or a cancellation is refused" do
    get base_app_identity_first_enrollment_completion_path(kind: "totp", error: "server_error", ri: "jp"),
        headers: @headers

    assert_response :bad_request
  end

  test "first-method mutations reject callers without an authenticated App session" do
    paths =
      %w(email totp).flat_map do |kind|
        [
          base_app_identity_first_enrollment_admission_path(kind:, ri: "jp"),
          base_app_identity_first_enrollment_completion_path(kind:, ri: "jp"),
        ]
      end

    assert_no_difference ["ClientFirstMethodEnrollment.count", "ClientEmail.count", "ClientTotpCredential.count"] do
      paths.each do |path|
        post path

        assert_response :redirect
      end
    end
  end

  test "Advanced mode cannot directly start a first email or TOTP enrollment" do
    @client.update!(security_mode_id: SecurityModeConfigurable::ADVANCED)
    assert_no_difference "ClientFirstMethodEnrollment.count" do
      %w(email totp).each do |kind|
        post base_app_identity_first_enrollment_admission_path(kind:, ri: "jp"), headers: @headers

        assert_response :forbidden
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
      post base_app_identity_first_enrollment_admission_path(kind: "totp", ri: "jp"), headers: @headers
    end
    assert_response :forbidden
  end

  test "a Secret sign-in cannot bootstrap a first authenticator" do
    session = browser_rp_session_for(@client, client_id: "base-app-ww", host: @host, session_public_id: nil)
    RpBaseAppSessionAuthenticationEvidence.find_by!(rp_session: session).update!(amr: ["secret"])

    get base_app_verification_path(return_target: "/identity/social/google", ri: "jp"), headers: @headers

    assert_response :success
    assert_empty inertia_props.dig("unavailable", "registrations")
    assert_no_difference "ClientFirstMethodEnrollment.count" do
      post base_app_identity_first_enrollment_admission_path(kind: "email", ri: "jp"), headers: @headers
    end
    assert_response :forbidden
  end
end

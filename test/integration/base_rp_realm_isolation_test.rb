# typed: false
# frozen_string_literal: true

require "test_helper"

class BaseRpRealmIsolationTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  APP_CLIENT_ID = RpCellBinding.fetch("rp_base_app").client_id
  ORG_CLIENT_ID = RpCellBinding.fetch("rp_base_org").client_id
  APP_HOST = Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
  ORG_HOST = Rails.configuration.x.boot_config.fetch(:hosts).base_staff.host
  %i(app org).each do |realm|
    test "#{realm} rejects the other realm's opaque state before exchanging the code" do
      other_realm = (realm == :app) ? :org : :app
      handle = SecureRandom.urlsafe_base64(32)
      state, attempt = pending_attempt(other_realm, handle:)

      assert_refused_callback(realm, handle:, state:, issuer: visa_origin(realm).origin)
      assert_equal "pending", attempt.reload.status
    end

    test "#{realm} rejects the other realm's issuer before exchanging the code" do
      other_realm = (realm == :app) ? :org : :app
      handle = SecureRandom.urlsafe_base64(32)
      state, attempt = pending_attempt(realm, handle:)

      assert_refused_callback(realm, handle:, state:, issuer: visa_origin(other_realm).origin)
      assert_equal "pending", attempt.reload.status
    end
  end

  test "a Base App RP cookie does not authenticate a browser on Base Org" do
    actor = Client.create!(
      security_mode_id: ClientSecurityMode::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    app_headers = as_user_headers(actor, host: APP_HOST, select_available_app_persona: false)
    host! ORG_HOST
    jwks_client = Object.new

    jwks_client.define_singleton_method(:lookup) do |_kid|
      flunk("an App-issued token must be rejected by issuer before Org key lookup")
    end

    as_rp_cell(ORG_CLIENT_ID) do
      OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { jwks_client }) do
        get "/dashboard", params: { ri: "jp" }, headers: { "Cookie" => app_headers.fetch("Cookie") }
      end
    end

    assert_response :see_other
    assert_equal "/sign", URI.parse(response.location).path
    query = Rack::Utils.parse_nested_query(URI.parse(response.location).query.to_s)

    assert_equal "jp", query.fetch("ri")
    assert_equal "/dashboard", query.fetch("target_link_uri")
    assert_includes set_cookie_names, OidcRpBrowserCredentialContract::ACCESS_COOKIE
    assert_includes set_cookie_names, OidcRpBrowserCredentialContract::SESSION_COOKIE
  end
  test "a Base Org session reference does not authenticate a browser on Base App" do
    cell = RpCellBinding.fetch("rp_base_org")
    operator = Operator.create!(security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE)
    rp_session = seed_rp_cell_session(
      cell:, issuer: visa_origin(:org).origin, subject: operator.public_id,
      sid: PublicId.generate, absolute_expires_at: 1.hour.from_now,
    )
    rp_session.update!(visa_status_valid_until: 3.minutes.from_now)

    host! ORG_HOST
    https!
    cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = rp_session.public_id
    as_rp_cell(ORG_CLIENT_ID) do
      get "/verification", params: { ri: "jp" }
    end

    assert_response :success

    host! APP_HOST
    https!
    cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = rp_session.public_id
    as_rp_cell(APP_CLIENT_ID) do
      get "/dashboard", params: { ri: "jp" }
    end

    assert_response :see_other
    assert_equal "/sign", URI.parse(response.location).path
    assert_predicate rp_session.reload, :active?
  end

  test "Org sign entry counts only active operator passkeys" do
    cell = RpCellBinding.fetch("rp_base_org")
    operator = Operator.create!(security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE)
    rp_session = seed_rp_cell_session(
      cell:, issuer: visa_origin(:org).origin, subject: operator.public_id,
      sid: PublicId.generate, absolute_expires_at: 1.hour.from_now,
    )
    rp_session.update!(visa_status_valid_until: 3.minutes.from_now)

    host! ORG_HOST
    https!
    cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = rp_session.public_id
    as_rp_cell(ORG_CLIENT_ID) do
      get "/sign", params: { ri: "jp" }

      assert_response :service_unavailable

      OperatorPasskeyTestSupport.give_two_active_passkeys!(operator)
      get "/sign", params: { ri: "jp" }

      assert_response :success

      operator.operator_passkeys.active.first.update!(status_id: OperatorPasskeyStatus::REVOKED)
      get "/sign", params: { ri: "jp" }

      assert_response :service_unavailable
    end
  end

  private

  def pending_attempt(realm, handle:)
    model = RpLoginAttemptPersistence.model_for(realm)
    origin = visa_origin(realm)
    state = SecureRandom.urlsafe_base64(32)
    sender = BaseFapiVisaClient.new(origin:, realm:).sender
    attempt = model.create!(
      client_id: model::CLIENT_ID, issuer: origin.origin, state_digest: Digest::SHA256.digest(state),
      handle_digest: model.handle_digest!(handle), nonce: "nonce", verifier: "v" * 43,
      sender_key_version: sender.version, dpop_jkt: sender.thumbprint, return_path: "/dashboard",
      status: "pending", expires_at: model.database_now + 30.minutes,
    )
    [state, attempt]
  end

  def visa_origin(realm)
    hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    host = (realm == :app) ? hosts.visa_service.host : hosts.visa_staff.host
    Oidc::AcmeServiceOrigin.from_configured_host(host, default_scheme: "https")
  end

  def assert_refused_callback(realm, handle:, state:, issuer:)
    host!((realm == :app) ? APP_HOST : ORG_HOST)
    https!
    cookies[BaseFapiSlotCookieValue::NAME] = handle
    visa = BaseFapiVisaClient.new(origin: visa_origin(realm), realm:)
    visa.stub(:redeem, ->(**) { flunk("a cross-realm callback must not exchange the code") }) do
      BaseFapiVisaClient.stub(:new, visa) do
        get("/oidc/callback", params: { state:, iss: issuer, code: "c" * 43, ri: "jp" })
      end
    end

    assert_response :see_other
    assert_equal "/sign/interruption", URI.parse(response.location).path
    assert_nil cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
  end
end

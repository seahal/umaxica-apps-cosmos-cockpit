# typed: false
# frozen_string_literal: true

require "test_helper"

class BaseAppOidcCallbackRouteTest < ActionDispatch::IntegrationTest
  test "the Base App callback is routed to its own controller" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")

    assert_routing(
      { method: :get, path: "https://#{host}/oidc/callback" },
      { controller: "base/app/oidc/callbacks", action: "show" },
    )
    assert_raises(ActionController::RoutingError) do
      Rails.application.routes.recognize_path("https://#{host}/oidc/authorization", method: :get)
    end
  end
end

class BaseAppOidcCallbackTest < ActionDispatch::IntegrationTest
  VISA_ISSUER = "https://visa.umaxica.app"
  CLIENT_ID = "base-app-ww"

  VisaHost = Data.define(:host)
  VisaHosts = Data.define(:base_service, :base_corporate, :base_staff, :visa_service, :visa_staff, :tech_staff)

  [42, 43, 44, 2_049].each do |length|
    test "the App FAPI callback accepts the code format only at 43 characters, given #{length}" do
      host!(ENV.fetch("PUBLIC_BASE_SERVICE_URL"))
      https!
      with_visa_service_config do
        visa, attempt, state = prepare_pending_code_attempt
        code = "c" * length
        exchanged = []
        redeem =
          lambda do |**fields|
            exchanged << fields.fetch(:code)
            raise BaseFapiVisaClient::ExchangeFailed, "test Visa refusal"
          end
        visa.stub(:redeem, redeem) do
          BaseFapiVisaClient.stub(:new, visa) do
            get("/oidc/callback", params: { state:, iss: VISA_ISSUER, code:, ri: "jp" })
          end
        end

        assert_response :see_other
        assert_equal "/sign/interruption", URI(response.location).path
        assert_equal((length == 43) ? [code] : [], exchanged)
        assert_equal((length == 43) ? "failed" : "pending", attempt.reload.status)
        assert_nil cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      end
    end
  end

  %i(id_token access_token refresh_token).each do |token_parameter|
    test "a front-channel #{token_parameter} is refused even with a bound FAPI code" do
      host!(ENV.fetch("PUBLIC_BASE_SERVICE_URL"))
      https!
      with_visa_service_config do
        _visa, attempt, state = prepare_pending_code_attempt
        parameters = { :state => state,
                       :iss => VISA_ISSUER,
                       :code => "c" * 43,
                       :ri => "jp",
                       token_parameter => "unexpected-token", }
        BaseFapiLoginExchangeOperation.stub(:new, ->(**) { flunk("a front-channel token must not enter exchange") }) do
          get("/oidc/callback", params: parameters)
        end

        assert_response :see_other
        assert_equal "/sign/interruption", URI(response.location).path
        assert_not_includes response.location, "unexpected-token"
        assert_equal "no-store", response.headers.fetch("Cache-Control")
        assert_nil cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
        assert_equal "pending", attempt.reload.status
      end
    end
  end

  test "missing and unrecognized opaque state are refused before code exchange" do
    host!(ENV.fetch("PUBLIC_BASE_SERVICE_URL"))
    https!
    with_visa_service_config do
      visa, attempt, state = prepare_pending_code_attempt
      wrong_state = state.reverse

      assert_not_equal state, wrong_state

      [nil, wrong_state].each do |presented_state|
        visa.stub(:redeem, ->(**) { flunk("invalid state must stop before code exchange") }) do
          BaseFapiVisaClient.stub(:new, visa) do
            get("/oidc/callback", params: { state: presented_state, iss: VISA_ISSUER, code: "c" * 43, ri: "jp" })
          end
        end

        assert_response :see_other
        assert_equal "/sign/interruption", URI(response.location).path
        assert_nil cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
        assert_equal "pending", attempt.reload.status
      end
    end
  end

  %w(login_required access_denied).each do |error|
    test "a bound #{error} ends the current attempt without reflecting the provider response" do
      host!(ENV.fetch("PUBLIC_BASE_SERVICE_URL"))
      https!
      with_visa_service_config do
        visa, attempt, state = prepare_pending_code_attempt

        visa.stub(:redeem, ->(**) { flunk("an authorization error must not exchange a code") }) do
          BaseFapiVisaClient.stub(:new, visa) do
            get(
              "/oidc/callback",
              params: { state:, iss: VISA_ISSUER, error:, error_description: "provider diagnostic", ri: "jp" },
            )
          end
        end

        assert_response :see_other
        target = URI(response.location)

        assert_equal "/sign/interruption", target.path
        assert_equal "/dashboard", Rack::Utils.parse_nested_query(target.query.to_s).fetch("target_link_uri")
        assert_not_includes response.location, "provider diagnostic"
        assert_not_includes response.location, state
        assert_equal "no-store", response.headers.fetch("Cache-Control")
        assert_equal "no-referrer", response.headers.fetch("Referrer-Policy")
        assert_nil cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
        assert_equal "failed", attempt.reload.status
      end
    end
  end

  test "an expired Base App session returns to the ordinary sign entry" do
    host! ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    https!
    cell = RpCellBinding.fetch("rp_base_app")
    initial = RpCallbackCommitter.call(
      cell:, issuer: VISA_ISSUER, subject: "renewal-subject", sid: "renewal-sid",
      absolute_expires_at: 1.hour.from_now,
      id_token_jti_digest: Digest::SHA256.hexdigest("initial-renewal-jti"),
      id_token_expires_at: 2.minutes.from_now,
      authentication_evidence: {
        "acr" => "urn:umaxica:base:normal",
        "amr" => ["pwd"],
        "auth_time" => Time.current.to_i - 60,
        "id_token_jti_digest" => Digest::SHA256.hexdigest("initial-renewal-jti"),
      },
    )

    assert_predicate initial, :success?

    initial.session.update!(absolute_expires_at: 1.second.ago)
    cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = initial.session.public_id

    get "/dashboard", params: { ri: "jp" }

    assert_response :see_other
    assert_equal "/sign", URI.parse(response.location).path
    assert_equal "/dashboard", Rack::Utils.parse_nested_query(URI.parse(response.location).query.to_s)
      .fetch("target_link_uri")
    assert_not_predicate initial.session.reload, :active?
    assert_equal "renewal-sid", initial.session.op_session_binding.sid
  end

  private

  def prepare_pending_code_attempt
    origin = Oidc::AcmeServiceOrigin.from(VISA_ISSUER, default_scheme: "https")
    visa = BaseFapiVisaClient.new(origin:, realm: :app)
    sender = visa.sender
    handle = SecureRandom.urlsafe_base64(32)
    state = SecureRandom.urlsafe_base64(32)
    attempt = RpLoginAttempt.create!(
      client_id: CLIENT_ID, issuer: origin.origin, state_digest: Digest::SHA256.digest(state),
      handle_digest: RpLoginAttempt.handle_digest!(handle), nonce: "nonce", verifier: "v" * 43,
      sender_key_version: sender.version, dpop_jkt: sender.thumbprint, return_path: "/dashboard",
      status: "pending", expires_at: RpLoginAttempt.database_now + 30.minutes,
    )
    cookies[BaseFapiSlotCookieValue::NAME] = handle
    [visa, attempt, state]
  end

  def with_visa_service_config
    current_hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    hosts = VisaHosts.new(
      base_service: current_hosts.base_service,
      base_corporate: current_hosts.base_corporate,
      base_staff: current_hosts.base_staff,
      tech_staff: current_hosts.tech_staff,
      visa_service: VisaHost.new("visa.umaxica.app"),
      visa_staff: current_hosts.visa_staff,
    )
    boot_config = Rails.configuration.x.boot_config.merge(hosts:)
    Rails.configuration.x.stub(:boot_config, boot_config) { yield }
  end
end

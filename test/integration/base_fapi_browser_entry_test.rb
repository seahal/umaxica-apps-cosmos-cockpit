# frozen_string_literal: true

require "test_helper"
require_relative "../support/rp_cell_session_helper"

class BaseFapiBrowserEntryTest < ActionDispatch::IntegrationTest
  include RpCellSessionHelper

  self.fixture_table_names = []

  test "a first login POST sends a slot cookie only after Visa accepts PAR" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
    https!
    get "/sign"
    follow_redirect! if response.redirect?

    assert_response :success
    assert_not_includes response.headers["Set-Cookie"].to_s, "__Host-rp_login_slot="

    handle = SecureRandom.urlsafe_base64(32)
    location = "https://visa.example.test/oauth/authorize?client_id=base-app-ww"
    operation = Minitest::Mock.new
    operation.expect(:call, BaseFapiLoginStartOperation::Result.new(outcome: :accepted, location:, handle:)) do |**args|
      args[:handle].nil?
    end
    BaseFapiLoginStartOperation.stub(:new, ->(**) { operation }) { post "/sign", params: { ri: "jp" } }

    assert_response :see_other
    assert_equal location, response.location
    cookie = response.headers["Set-Cookie"].to_s

    assert_includes cookie, "__Host-rp_login_slot=#{handle}"
    assert_includes cookie, "secure"
    assert_includes cookie, "httponly"
    assert_mock operation
  end

  %i(app org).each do |realm|
    test "#{realm} sign entry displays retry guidance when Visa returns an HTML 503" do
      hosts = Rails.configuration.x.boot_config.fetch(:hosts)
      host!((realm == :app) ? hosts.base_service.host : hosts.base_staff.host)
      https!
      stubs =
        Faraday::Adapter::Test::Stubs.new do |stub|
          stub.post("/oauth/par") { [503, { "Content-Type" => "text/html" }, "<h1>Upstream unavailable</h1>"] }
        end
      connection =
        Faraday.new do |builder|
          builder.request(:url_encoded)
          builder.adapter(:test, stubs)
        end

      OidcOpDiscoveryClient.stub(:endpoint, "https://visa.example.test/oauth/par") do
        OutboundHttp::Connection.stub(:build, connection) do
          TestSupport::OutboundHttpGuard.allow do
            post "/sign", params: { ri: "jp", lx: "ja", target_link_uri: "/dashboard" }
          end
        end
      end

      assert_response :service_unavailable
      assert_equal "no-store", response.headers["Cache-Control"]
      assert_equal "text/plain", response.media_type
      assert_equal I18n.t("oidc_rp.retry_later", locale: :ja), response.body
      assert_not_includes response.body, "Upstream unavailable"
      assert_not_includes response.headers["Set-Cookie"].to_s, "__Host-rp_login_slot="
      stubs.verify_stubbed_calls
    end
  end

  test "an old toggle URL does not start or replace a login attempt" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
    https!

    assert_no_difference -> { RpLoginAttempt.count } do
      get "/sign", params: { ri: "jp", previous_state: "s" * 43, toggle_ref: "t" * 43 }
    end

    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_select "input[name='toggle_ref']", count: 0
    assert_select "input[name='previous_state']", count: 0
  end

  test "duplicate authorization response parameters are refused without issuing a session" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
    https!
    get "/oidc/callback?state=one&state=two&iss=issuer&code=code"

    assert_response :see_other
    assert_match(%r{/sign/interruption}, response.location)
    assert_not_includes response.headers["Set-Cookie"].to_s, "__Host-rp_login_slot"
  end

  test "an App authorization refusal lets the user start a new sign-in" do
    hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    host! hosts.base_service.host
    https!
    origin = Oidc::AcmeServiceOrigin.from_configured_host(hosts.visa_service.host, default_scheme: "https")
    sender = BaseFapiVisaClient.new(origin:, realm: :app).sender
    handle = SecureRandom.urlsafe_base64(32)
    state = SecureRandom.urlsafe_base64(32)
    RpLoginAttempt.create!(
      client_id: RpLoginAttempt::CLIENT_ID, issuer: origin.origin, state_digest: Digest::SHA256.digest(state),
      handle_digest: RpLoginAttempt.handle_digest!(handle), nonce: "nonce", verifier: "v" * 43,
      sender_key_version: sender.version, dpop_jkt: sender.thumbprint, return_path: "/dashboard",
      status: "pending", expires_at: RpLoginAttempt.database_now + 30.minutes,
    )
    cookies[BaseFapiSlotCookieValue::NAME] = handle
    get "/oidc/callback", params: { state:, iss: origin.origin, error: "access_denied" }

    assert_response :see_other
    assert_equal "/sign/interruption", URI.parse(response.location).path
    follow_redirect! while response.redirect?

    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_select "h1", I18n.t("oidc_rp.interruption.title", locale: :ja)
    assert_select "p", I18n.t("oidc_rp.interruption.body", locale: :ja)
    assert_select "a[href^='/sign?']", text: I18n.t("oidc_rp.interruption.sign_in", locale: :ja)
    assert_not_includes response.body, "access_denied"
    assert_nil cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
  end

  test "a response containing a front-channel token is refused before code exchange" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
    https!

    BaseFapiLoginExchangeOperation.stub(:new, ->(**) { flunk("unexpected code exchange") }) do
      get "/oidc/callback", params: { state: "state", iss: "issuer", code: "code", id_token: "token" }
    end

    assert_response :see_other
    assert_match(%r{/sign/interruption}, response.location)
  end

  %i(confirmed stale_epoch general_deactivation).each do |condition|
    test "a bound callback for #{condition} always refuses credentials and only reveals confirmed withdrawal" do
      hosts = Rails.configuration.x.boot_config.fetch(:hosts)
      host! hosts.base_service.host
      https!
      origin = Oidc::AcmeServiceOrigin.from_configured_host(hosts.visa_service.host, default_scheme: "https")
      visa = BaseFapiVisaClient.new(origin:, realm: :app)
      sender = visa.sender
      handle = SecureRandom.urlsafe_base64(32)
      state = SecureRandom.urlsafe_base64(32)
      code = SecureRandom.urlsafe_base64(32)
      nonce = SecureRandom.urlsafe_base64(32)
      attempt = RpLoginAttempt.create!(
        handle_digest: RpLoginAttempt.handle_digest!(handle), state_digest: Digest::SHA256.digest(state),
        client_id: RpLoginAttempt::CLIENT_ID, issuer: origin.origin, nonce:, verifier: "v" * 43,
        sender_key_version: sender.version, dpop_jkt: sender.thumbprint, return_path: "/dashboard",
        status: "pending", expires_at: RpLoginAttempt.database_now + 30.minutes,
      )
      confirmed_at = Client.database_now - (745 * 3600)
      actor = Client.create!(
        security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE,
        created_at: confirmed_at - 1.day,
      )
      unless condition == :general_deactivation
        flow = ClientWithdrawalFlow.create!(client: actor, status_id: ClientWithdrawalFlowStatus::DISCARDED)
        ClientWithdrawalConfirmation.create!(
          client: actor, client_withdrawal_flow: flow, cause: "self", confirmed_at:,
          recovery_available_at: confirmed_at + 3600, early_termination_available_at: confirmed_at + 7.days.to_i,
          access_deadline_at: confirmed_at + (744 * 3600),
        )
      end
      actor.update!(
        withdrawal_started_at: confirmed_at, deactivated_at: confirmed_at, discard_at: confirmed_at,
        purge_eligible_at: confirmed_at + (744 * 3600),
      )
      original_epoch = actor.authentication_epoch
      IdentityAuthenticationStopRecorder.call(actor:, reason: "withdrawal_suspend") if condition == :stale_epoch
      now = Time.current.to_i
      claims = {
        "iss" => origin.origin,
        "aud" => [RpLoginAttempt::CLIENT_ID],
        "sub" => actor.public_id,
        "sid" => PublicId.generate,
        "jti" => SecureRandom.uuid,
        "iat" => now,
        "nbf" => now,
        "auth_time" => now,
        "exp" => now + 300,
        "acr" => "aal1",
        "amr" => ["passkey"],
        "act" => "client",
        "typ" => "id-token+jwt",
        "nonce" => nonce,
        "authentication_epoch" => original_epoch,
      }
      key = OpenSSL::PKey::RSA.generate(3072)
      token = JWT.encode(claims, key, "PS256", { typ: "id-token+jwt", kid: "visa-frozen-fixture" })
      lookup = Minitest::Mock.new
      lookup.expect(
        :lookup, OidcOpJwksClient::Lookup.new(status: :found, key: key.public_key, reason: nil),
        ["visa-frozen-fixture"],
      )
      refresh_credential = BaseFapiVisaClient::RefreshCredential.new(
        token: "fixture-frozen-refresh", expires_at: Time.at(now + 1800).utc,
      )
      redemption = BaseFapiVisaClient::Redemption.new(id_token: token, refresh_credential:)
      headers = { "Cookie" => "__Host-rp_login_slot=#{handle}" }

      credential_counts = [
        -> { RpBaseAppSession.count }, -> { RpLoginAttemptSession.count }, -> { RpBaseAppSessionRefreshToken.count },
      ]
      assert_no_difference credential_counts do
        BaseFapiVisaClient.stub(:new, visa) do
          visa.stub(:redeem, ->(**) { flunk("wrong browser state reached Visa") }) do
            get "/oidc/callback", params: { state: state.reverse, iss: origin.origin, code: }, headers:
          end

          assert_response :see_other
          assert_equal "/sign/interruption", URI(response.location).path
          assert_equal "pending", attempt.reload.status
          visa.stub(:redeem, redemption) do
            OidcOpDiscoveryClient.stub(:endpoint, "#{origin.origin}/discovered-keys") do
              OidcOpJwksClient.stub(:for_jwks_uri, lookup) do
                get "/oidc/callback", params: { state:, iss: origin.origin, code: }, headers:
              end
            end
          end
        end
      end

      if condition == :confirmed
        assert_response :forbidden
        assert_equal "text/plain", response.media_type
        assert_equal "凍結されたアカウントです", response.body
      else
        assert_response :see_other
        assert_equal "/sign/interruption", URI(response.location).path
        assert_not_includes response.body, "凍結されたアカウントです"
      end

      assert_equal "no-store", response.headers.fetch("Cache-Control")
      assert_equal "failed", attempt.reload.status
      assert_nil cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      assert_mock lookup
    end
  end

  {
    app: [RpBaseAppOpSessionBinding, RpBaseAppSession, "client"],
    org: [RpBaseOrgOpSessionBinding, RpBaseOrgSession, "operator"],
  }.each do |realm, (binding_model, session_model, actor_kind)|
    test "the #{realm} callback verifies Visa's signed token and commits without the unavailable refresh endpoint" do
      hosts = Rails.configuration.x.boot_config.fetch(:hosts)
      base_host = (realm == :app) ? hosts.base_service.host : hosts.base_staff.host
      visa_host = (realm == :app) ? hosts.visa_service.host : hosts.visa_staff.host
      host! base_host
      https!
      origin = Oidc::AcmeServiceOrigin.from_configured_host(visa_host, default_scheme: "https")
      visa = BaseFapiVisaClient.new(origin:, realm:)
      sender = visa.sender
      handle = SecureRandom.urlsafe_base64(32)
      state = SecureRandom.urlsafe_base64(32)
      code = SecureRandom.urlsafe_base64(32)
      nonce = SecureRandom.urlsafe_base64(32)
      verifier = SecureRandom.urlsafe_base64(32)
      attempt_model = RpLoginAttemptPersistence.model_for(realm)
      attempt = attempt_model.create!(
        handle_digest: attempt_model.handle_digest!(handle), state_digest: Digest::SHA256.digest(state),
        client_id: attempt_model::CLIENT_ID, issuer: origin.origin, nonce:, verifier:,
        sender_key_version: sender.version, dpop_jkt: sender.thumbprint, return_path: "/dashboard",
        status: "pending", expires_at: attempt_model.database_now + 30.minutes,
      )
      now = Time.current.to_i
      actor =
        if realm == :app
          Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
        else
          Operator.create!(security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE)
        end
      subject = actor.public_id
      sid = PublicId.generate
      claims = {
        "iss" => origin.origin,
        "aud" => [attempt_model::CLIENT_ID],
        "sub" => subject,
        "sid" => sid,
        "jti" => SecureRandom.uuid,
        "iat" => now,
        "nbf" => now,
        "auth_time" => now,
        "exp" => now + 300,
        "acr" => "aal2",
        "amr" => ["passkey"],
        "act" => actor_kind,
        "typ" => "id-token+jwt",
        "nonce" => nonce,
      }
      claims["authentication_epoch"] = actor.authentication_epoch if realm == :app
      visa_key = OpenSSL::PKey::RSA.generate(3072)
      token = JWT.encode(claims, visa_key, "PS256", { typ: "id-token+jwt", kid: "visa-fixture-key" })
      lookup = Minitest::Mock.new
      lookup.expect(
        :lookup, OidcOpJwksClient::Lookup.new(status: :found, key: visa_key.public_key, reason: nil),
        ["visa-fixture-key"],
      )
      refresh_token = "fixture-refresh-#{realm}"
      refresh_expires_at = Time.at(now + 1800).utc
      refresh_credential = BaseFapiVisaClient::RefreshCredential.new(
        token: refresh_token, expires_at: refresh_expires_at,
      )
      redemption = BaseFapiVisaClient::Redemption.new(id_token: token, refresh_credential:)
      redeem =
        lambda do |**fields|
          assert_equal(
            { code:, verifier:, sender:, redirect_uri: "https://#{base_host}/oidc/callback" },
            fields,
          )
          redemption
        end
      headers = { "Cookie" => "__Host-rp_login_slot=#{handle}; __Secure-display-snapshot=previous-projection" }
      other_session_model = (realm == :app) ? RpBaseOrgSession : RpBaseAppSession
      other_session_count = other_session_model.count

      BaseFapiVisaClient.stub(:new, visa) do
        visa.stub(:redeem, ->(**) { flunk("mismatched issuer reached Visa") }) do
          get "/oidc/callback", params: { state:, iss: "https://wrong.example.test", code: }, headers:
        end

        assert_response :see_other
        assert_equal "/sign/interruption", URI(response.location).path
        assert_equal "pending", attempt.reload.status
        assert_no_match(
          Regexp.union(OidcRpBrowserCredentialContract::SESSION_COOKIE, "__Secure-display-snapshot="),
          response.headers["Set-Cookie"].to_s,
        )
        visa.stub(:redeem, redeem) do
          status_requests = []
          unavailable_status =
            lambda do |**fields|
              status_requests << fields
              raise BaseFapiVisaClient::ExchangeFailed, "Visa refresh returned 503"
            end
          visa.stub(:refresh, unavailable_status) do
            endpoint = "#{origin.origin}/discovered-keys"
            OidcOpDiscoveryClient.stub(:endpoint, endpoint) do
              client_for_uri = ->(uri) { assert_equal(endpoint, uri) && lookup }
              OidcOpJwksClient.stub(:for_jwks_uri, client_for_uri) do
                get "/oidc/callback", params: { state:, iss: origin.origin, code: }, headers:
              end
            end
          end

          assert_empty status_requests
        end
      end

      assert_response :see_other
      assert_equal "completed", attempt.reload.status
      assert_equal "/dashboard", URI(response.location).path
      assert_equal "no-store", response.headers.fetch("Cache-Control")
      assert_equal "no-referrer", response.headers.fetch("Referrer-Policy")
      assert_empty [state, code].select { |value| response.location.include?(value) }
      response_headers = response.headers.to_h.to_s

      assert [token, refresh_token].none? { |credential| response_headers.include?(credential) },
             "callback headers must keep Visa credentials server-side"
      assert [token, refresh_token].none? { |credential| response.body.include?(credential) },
             "callback body must keep Visa credentials server-side"
      binding = binding_model.preload(:identity_binding).find_by!(sid:)
      rp_session = session_model.find_by!(op_session_binding_id: binding.id)

      assert_equal other_session_count, other_session_model.count
      if realm == :app
        assert_equal rp_session.id, RpLoginAttemptSession.find_by!(rp_login_attempt_id: attempt.id).rp_session_id
      end

      assert_equal subject, binding.identity_binding.subject
      expected_cookies = [
        "#{OidcRpBrowserCredentialContract::SESSION_COOKIE}=#{rp_session.public_id}",
        "__Secure-display-snapshot=;",
      ]

      assert expected_cookies.all? { |entry| response.headers["Set-Cookie"].to_s.include?(entry) },
             "callback must install the RP session and clear the former display snapshot"
      assert_mock lookup
      assert_equal token, rp_session.logout_id_token_hint
      refresh_class = (realm == :app) ? RpBaseAppSessionRefreshToken : RpBaseOrgSessionRefreshToken
      stored_refresh = refresh_class.find_by!(rp_session: rp_session)

      assert_equal refresh_token, stored_refresh.refresh_token
      assert_equal refresh_expires_at, stored_refresh.refresh_expires_at
      assert_not_includes stored_refresh.read_attribute_before_type_cast("refresh_token"), refresh_token
      assert_not_equal token, rp_session.read_attribute_before_type_cast("logout_id_token_hint")
      assert_operator rp_session.visa_status_valid_until, :>, session_model.database_now

      if realm == :app
        get "/dashboard", params: { ri: "jp" }, headers: {
          "Cookie" => "#{OidcRpBrowserCredentialContract::SESSION_COOKIE}=#{rp_session.public_id}",
        }

        assert_response :redirect
        assert_equal base_app_selector_path, URI(response.location).path
      end

      RpCellSessionRevoker.record_inactive!(binding)

      assert_not_predicate rp_session.reload, :active?
      assert_not refresh_class.exists?(rp_session: rp_session)
    end
  end

  test "the neutral App entry refuses an established server-side session" do
    hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    host! hosts.base_service.host
    https!
    issuer = Oidc::AcmeServiceOrigin.from_configured_host(hosts.visa_service.host, default_scheme: "https").origin
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    identity_keys = { issuer:, realm: "app", client_id: "base-app-ww" }
    identity_binding = RpBaseAppIdentityBinding.create!(
      **identity_keys, subject: actor.public_id, principal: RpBaseAppPrincipal.create!,
    )
    binding = RpBaseAppOpSessionBinding.create!(**identity_keys, sid: PublicId.generate, identity_binding:)
    rp_session = RpBaseAppSession.create!(
      op_session_binding: binding, absolute_expires_at: 1.hour.from_now,
      installed_generation: 0, visa_status_valid_until: 3.minutes.from_now,
    )
    RpBaseAppSessionAuthenticationEvidence.create!(
      rp_session:, acr: "aal2", amr: ["passkey"], auth_time: Time.current.to_i,
      id_token_jti_digest: Digest::SHA256.hexdigest(SecureRandom.uuid),
      authentication_context: AuthenticationContextValue::NORMAL_KEY,
    )
    cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = rp_session.public_id

    assert_no_difference -> { RpLoginAttempt.count } do
      get "/sign", params: { ri: "jp" }
    end

    assert_response :forbidden
    assert_equal I18n.t("errors.messages.operation_not_permitted"), response.body
    assert_equal "no-store", response.headers["Cache-Control"]

    assert_no_difference -> { RpLoginAttempt.count } do
      post "/sign", params: { ri: "jp" }, headers: {
        "Origin" => request.base_url, "Sec-Fetch-Site" => "same-origin",
      }
    end

    assert_response :forbidden
    assert_equal I18n.t("errors.messages.operation_not_permitted"), response.body
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_predicate rp_session.reload, :active?
  end

  test "Org sign entry and callback select the Org client and canonical callback" do
    hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    host! hosts.base_staff.host
    https!
    get "/sign"
    follow_redirect! if response.redirect?

    assert_response :success

    start =
      lambda do |realm:, redirect_uri:, **|
        assert_equal :org, realm
        assert_equal "/oidc/callback", URI(redirect_uri).path
        operation = Minitest::Mock.new
        operation.expect(
          :call,
          BaseFapiLoginStartOperation::Result.new(
            outcome: :conflict, location: nil,
            handle: nil,
          ),
        ) do |**|
          true
        end
        operation
      end
    BaseFapiLoginStartOperation.stub(:new, start) { post "/sign", params: { ri: "jp" } }

    assert_response :see_other
    assert_equal "/sign", URI(response.location).path

    handle = SecureRandom.urlsafe_base64(32)
    exchange =
      lambda do |realm:, redirect_uri:, **|
        assert_equal :org, realm
        assert_equal "/oidc/callback", URI(redirect_uri).path
        operation = Minitest::Mock.new
        operation.expect(:call, BaseFapiLoginExchangeOperation::Result.new(outcome: :interrupted)) do |**args|
          args[:handle] == handle
        end
        operation
      end
    BaseFapiLoginExchangeOperation.stub(:new, exchange) do
      get "/oidc/callback", params: { state: "state", iss: "issuer", code: "code" },
                            headers: { "Cookie" => "__Host-rp_login_slot=#{handle}" }
    end

    assert_response :see_other
    assert_match(%r{/sign/interruption}, response.location)
  end

  test "App refuses a new start for a live session before PAR" do
    host = Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
    host! host
    https!
    actor = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    as_rp_cell("base-app-ww") do
      headers = as_user_headers(actor, host:)
      BaseFapiLoginStartOperation.stub(:new, ->(**) { flunk("unexpected PAR start") }) do
        post "/sign", params: { ri: "jp" }, headers:
      end

      assert_response :forbidden
      assert_equal "text/plain", response.media_type
      assert_includes response.headers.fetch("Cache-Control"), "no-store"
      assert_nil response.headers["Location"]
      assert_nil response.headers["Set-Cookie"]
    end
  end
end

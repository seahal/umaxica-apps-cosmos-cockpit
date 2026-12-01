# frozen_string_literal: true

require "test_helper"

class Base::App::Identity::SocialControllerTest < ActionDispatch::IntegrationTest
  fixtures :clients

  setup do
    @host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! @host
    https!
    @client = clients(:one)
  end

  test "provider pages require step-up via VerificationBase before showing status or unlink confirmation" do
    ClientExternalIdentity.create!(
      client: @client, provider: "google", issuer: "https://accounts.google.com", subject: "step-up-private-subject",
      audience: "step-up-private-audience", verification_authority: "verified-ceremony", verified_at: Time.current,
    )
    @client.client_emails.create!(
      address: "#{@client.public_id}@example.com", user_email_status_id: ClientEmailStatus::VERIFIED,
      binding_finalized_at: Time.current,
    )
    headers = as_user_headers(@client, host: @host, select_available_app_persona: false)

    get base_app_identity_social_path("google", ri: "jp"), headers: headers

    assert_response :unauthorized
    assert_includes response.headers.fetch("WWW-Authenticate"), "insufficient_user_authentication"
    assert_not_includes response.body, "step-up-private-subject"

    nav_headers = headers.merge("Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document")
    get base_app_identity_social_path("google", ri: "jp"), headers: nav_headers

    assert_response :see_other
    assert_redirected_to base_app_verification_path(
      return_target: "/identity/social/google", ri: "jp", scope: "settings_social_unlink",
    )

    get edit_base_app_identity_social_path("google", ri: "jp"), headers: nav_headers

    assert_response :see_other
    assert_redirected_to base_app_verification_path(
      return_target: "/identity/social/google/edit", ri: "jp", scope: "settings_social_unlink",
    )
  end

  test "provider page navigation without any usable step-up method lands on the step-up page" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    headers = as_user_headers(actor, host: @host, select_available_app_persona: false)
    nav_headers = headers.merge("Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document")

    get base_app_identity_social_path("google", ri: "jp"), headers: nav_headers

    assert_redirected_to base_app_verification_path(
      return_target: "/identity/social/google", ri: "jp", scope: "settings_social_link",
    ), status: :see_other
    assert_includes response.headers.fetch("Cache-Control"), "no-store"
  end

  test "provider page fetch without any usable step-up method returns the challenge" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    headers = as_user_headers(actor, host: @host, select_available_app_persona: false)

    get base_app_identity_social_path("google", ri: "jp"), headers: headers

    assert_response :unauthorized
    assert_includes response.headers.fetch("WWW-Authenticate"), "insufficient_user_authentication"
    assert_includes response.headers.fetch("Cache-Control"), "no-store"
  end

  test "provider pages expose only the current client's three display states after step-up" do
    google = ClientExternalIdentity.create!(
      client: @client, provider: "google", issuer: "https://accounts.google.com", subject: "private-social-subject",
      audience: "private-social-audience", verification_authority: "verified-ceremony", verified_at: Time.current,
    )
    ClientExternalIdentity.create!(
      client: clients(:two), provider: "apple", issuer: "https://appleid.apple.com", subject: "other-owner-subject",
      audience: "other-owner-audience", verification_authority: "verified-ceremony", verified_at: Time.current,
    )
    headers = as_user_headers(@client, host: @host, select_available_app_persona: false)
    StepUpEvidenceResolver.stub(:call, Object.new) do
      get base_app_identity_social_path("google", ri: "jp"), headers: headers

      assert_response :success
      assert_equal base_app_identity_path(ri: "jp"), inertia_props.dig("up_link", "href")
      assert_equal(
        { "name" => "Google", "status_label" => I18n.t("base.shared.identity.social_identities.linked") },
        inertia_props.fetch("provider"),
      )
      assert_equal edit_base_app_identity_social_path("google", ri: "jp"), inertia_props.dig("unlink", "href")
      assert_instance_of TrueClass, inertia_props.fetch("unlink").fetch("available")
      assert_nil inertia_props.dig("unlink", "unavailable_reason")
      [google.subject, google.issuer, google.audience].each { |value| assert_not_includes response.body, value }

      get base_app_identity_social_path("apple", ri: "jp"), headers: headers

      assert_response :success
      assert_equal(
        { "name" => "Apple", "status_label" => I18n.t("base.shared.identity.social_identities.unlinked") },
        inertia_props.fetch("provider"),
      )
      assert_nil inertia_props.fetch("unlink")
      assert_equal(
        { "action" => base_app_identity_social_start_path(ri: "jp"),
          "provider" => "apple",
          "label" => I18n.t("base.shared.identity.social_identities.link_submit"),
          "available" => false,
          "unavailable_reason" => I18n.t("base.shared.identity.social_identities.link_unavailable"), },
        inertia_props.fetch("link"),
      )
      assert_select "main form", count: 0
      assert_not_includes response.body, "other-owner-subject"

      google.update!(state: "consent_revoked")
      get base_app_identity_social_path("google", ri: "jp"), headers: headers

      assert_response :success
      assert_equal I18n.t("base.shared.identity.social_identities.provider_revoked"),
                   inertia_props.dig("provider", "status_label")
      assert_equal edit_base_app_identity_social_path("google", ri: "jp"), inertia_props.dig("unlink", "href")
      assert_instance_of TrueClass, inertia_props.fetch("unlink").fetch("available")
      assert_nil inertia_props.dig("unlink", "unavailable_reason")
      [google.subject, google.issuer, google.audience].each { |value| assert_not_includes response.body, value }
    end
  end

  test "unsupported providers are outside the route and unauthenticated provider visits go to sign in" do
    get "/identity/social/entra?ri=jp"

    assert_response :not_found

    get base_app_identity_social_path("apple", ri: "jp")

    assert_response :redirect
    assert_equal base_app_sign_show_path, URI.parse(response.location).path
  end

  test "the retired App social list and its provider paths return not found" do
    get "/identity/social_identities?ri=jp"

    assert_response :not_found

    get "/identity/social_identities/apple?ri=jp"

    assert_response :not_found
  end

  test "a public completion handle without the initiating browser binding renders no form" do
    headers = as_user_headers(@client, host: @host, select_available_app_persona: false)
    get(
      base_app_identity_social_completion_path(flow_id: PublicId.generate, flow_version: 2, ri: "jp"),
      headers: headers,
    )

    assert_response :not_found
    assert_equal "no-referrer", response.headers["Referrer-Policy"]
    assert_includes response.headers["Cache-Control"], "no-store"
    assert_not_includes response.body, "result_ref"
  end

  test "link posts require a Base App form token before accessing the trial" do
    original = ActionController::Base.allow_forgery_protection
    headers = as_user_headers(@client, host: @host, select_available_app_persona: false)
    Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).each { |key, value| cookies[key] = value }
    ActionController::Base.allow_forgery_protection = true
    provider_path = base_app_identity_social_path("google", ri: "jp")
    StepUpEvidenceResolver.stub(:call, Object.new) { get(provider_path) }

    assert_response :success
    token = css_select('meta[name="csrf-token"]').sole["content"]
    origin_headers = { "Sec-Fetch-Site" => "same-origin", "Origin" => request.base_url }
    start_path = base_app_identity_social_start_path(ri: "jp")
    paths = [start_path, base_app_identity_social_preparation_path(ri: "jp"),
             base_app_identity_social_completion_path(ri: "jp"),]

    assert_no_difference -> { RpSocialLinkAttempt.count } do
      paths.each do |path|
        post(path, headers: origin_headers)

        assert_response :unprocessable_content
      end
      post(start_path, params: { provider: "google", authenticity_token: token }, headers: origin_headers)

      assert_response :service_unavailable
      Flipper.enable(:base_app_google_link_available)
      StepUpEvidenceResolver.stub(:call, Object.new) do
        get(provider_path)

        assert_equal(
          { "action" => start_path,
            "provider" => "google",
            "label" => I18n.t("base.shared.identity.social_identities.link_submit"),
            "available" => true,
            "unavailable_reason" => nil, },
          inertia_props.fetch("link"),
        )
        get(base_app_identity_social_path("apple", ri: "jp"))

        assert_equal(
          { "action" => start_path,
            "provider" => "apple",
            "label" => I18n.t("base.shared.identity.social_identities.link_submit"),
            "available" => false,
            "unavailable_reason" => I18n.t("base.shared.identity.social_identities.link_unavailable"), },
          inertia_props.fetch("link"),
        )
      end
      post(start_path, params: { provider: "apple", authenticity_token: token }, headers: origin_headers)

      assert_response :service_unavailable
      post(start_path, params: { provider: "google", authenticity_token: token }, headers: origin_headers)

      assert_response :unauthorized
      assert_equal "settings_social_link", response.headers["X-Step-Up-Scope"]
    end
  ensure
    Flipper.disable(:base_app_google_link_available)
    ActionController::Base.allow_forgery_protection = original
  end

  test "only the initiating Base App browser can exchange a signed preparation challenge" do
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    headers = as_user_headers(@client, host: @host, select_available_app_persona: false)
    auth_cookies = Rack::Utils.parse_cookies_header(headers.fetch("Cookie"))
    auth_cookies.each { |key, value| cookies[key] = value }
    StepUpEvidenceResolver.stub(:call, Object.new) { get(base_app_identity_social_path("google", ri: "jp")) }

    assert_response :success
    token = css_select('meta[name="csrf-token"]').sole["content"]
    origin_headers = { "Sec-Fetch-Site" => "same-origin", "Origin" => request.base_url }
    Flipper.enable(:base_app_google_link_available)
    StepUpEvidenceResolver.stub(:call, Object.new) do
      StepUpEvidenceVerifier.stub(:call, true) do
        post(
          base_app_identity_social_start_path(ri: "jp"),
          params: { provider: "google", authenticity_token: token }, headers: origin_headers,
        )
      end
    end

    assert_response :see_other
    flow = URI.decode_www_form(URI.parse(response.location).query).to_h
    now = Time.current.to_i
    challenge_key = OpenSSL::PKey::RSA.generate(2048)
    challenge = JWT.encode(
      { "iss" => ClientRegistrationPeerValue.auth_origin,
        "aud" => ClientRegistrationPeerValue.base_origin,
        "iat" => now,
        "exp" => now + 60,
        "flow_id" => flow.fetch("flow_id"),
        "flow_version" => 0,
        "challenge_id" => "a" * 43,
        "access_browser_digest" => "b" * 64, },
      challenge_key, "PS256", kid: "access-test", typ: SocialLinkStartMessageValue::CHALLENGE_TYPE,
    )
    jwks = Minitest::Mock.new
    lookup = OidcOpJwksClient::Lookup.new(status: :found, key: challenge_key.public_key, reason: nil)
    3.times { jwks.expect(:lookup, lookup, ["access-test"]) }
    recipient = OpenSSL::PKey::RSA.generate(3072)
    credentials = Rails.application.credentials
    original_dig = credentials.method(:dig)
    key_lookup =
      lambda do |*keys|
        (keys == [:social_link, :access_recipient_public_key]) ? recipient.public_to_pem : original_dig.call(*keys)
      end
    path = base_app_identity_social_preparation_path(ri: "jp")

    OidcOpJwksClient.stub(:for_jwks_uri, jwks) do
      other = open_session
      other.host!(@host)
      other.https!
      auth_cookies.each { |key, value| other.cookies[key] = value }
      other.get(path, params: { link_challenge: challenge })

      assert_equal 422, other.response.status

      get(path, params: { link_challenge: challenge })

      assert_response :ok
      token = css_select('input[name="authenticity_token"]').sole["value"]
      credentials.stub(:dig, key_lookup) do
        post(path, params: { link_challenge: challenge, authenticity_token: token }, headers: origin_headers)
      end

      assert_response :see_other
    end
    assert_mock jwks
    destination = URI.parse(response.location)
    encrypted = URI.decode_www_form(destination.query).to_h.fetch("link_handoff")
    signed = SocialLinkHandoffEnvelopeValue.open(encrypted, recipient:)
    handoff = SocialLinkStartMessageValue.verify(
      signed, type: SocialLinkStartMessageValue::HANDOFF_TYPE, issuer: ClientRegistrationPeerValue.base_origin,
              audience: ClientRegistrationPeerValue.auth_origin,
              key_lookup: ->(kid) { JitSecurityJwtKeyring.public_key_for(kid, issuer_id: "surface:BASE_APP") },
    )

    assert_equal "/social/link_handoff", destination.path
    assert_equal flow.fetch("flow_id"), handoff.fetch("flow_id")
    assert_equal "a" * 43, handoff.fetch("challenge_id")
    assert_not_includes encrypted, handoff.fetch("attempt_ref")
    assert_equal "issued", RpSocialLinkAttempt.find_by!(public_id: flow.fetch("flow_id")).state
  ensure
    Flipper.disable(:base_app_google_link_available)
    ActionController::Base.allow_forgery_protection = original
  end

  test "confirmation names the provider and a valid submission without evidence starts step-up" do
    original_forgery_protection = ActionController::Base.allow_forgery_protection
    binding = ClientExternalIdentity.create!(
      client: @client, provider: "apple", issuer: "https://appleid.apple.com", subject: "confirmation-private-subject",
      audience: "confirmation-private-audience", verification_authority: "verified-ceremony",
      verified_at: Time.current, state: "account_deleted",
    )
    headers = as_user_headers(@client, host: @host, select_available_app_persona: false)
    Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).each { |key, value| cookies[key] = value }
    ActionController::Base.allow_forgery_protection = true
    StepUpEvidenceResolver.stub(:call, Object.new) { get(edit_base_app_identity_social_path("apple", ri: "jp")) }

    assert_response :success
    assert_equal I18n.t("base.shared.identity.social_identities.unlink_title", provider: "Apple"),
                 inertia_props.fetch("title")
    assert_equal I18n.t("base.shared.identity.social_identities.unlink_confirmation", provider: "Apple"),
                 inertia_props.fetch("description")
    path = base_app_identity_social_path("apple", ri: "jp")

    assert_equal path, inertia_props.dig("form", "action")
    assert_instance_of TrueClass, inertia_props.fetch("form").fetch("available")
    assert_nil inertia_props.dig("form", "unavailable_reason")
    [binding.subject, binding.issuer, binding.audience].each { |value| assert_not_includes response.body, value }

    token = css_select('meta[name="csrf-token"]').sole["content"]
    same_origin = { "Sec-Fetch-Site" => "same-origin", "Origin" => request.base_url }

    assert_no_difference -> { ClientSocialAuditOutbox.count } do
      post(path, params: { _method: "delete" }, headers: same_origin)

      assert_response :unprocessable_content

      post(
        path, params: { _method: "delete", authenticity_token: token },
              headers: { "Sec-Fetch-Site" => "cross-site", "Origin" => "https://example.test" },
      )

      assert_response :unprocessable_content

      post(path, params: { _method: "delete", authenticity_token: token }, headers: same_origin)

      assert_response :unauthorized
      assert_equal "settings_social_unlink", response.headers["X-Step-Up-Scope"]
    end
    assert_nil binding.reload.released_at
    assert_equal "account_deleted", binding.state
  ensure
    ActionController::Base.allow_forgery_protection = original_forgery_protection
  end

  test "unlink after step-up requires Turnstile and records one SOCIAL_UNLINKED activity" do
    binding = ClientExternalIdentity.create!(
      client: @client, provider: "apple", issuer: "https://appleid.apple.com", subject: "unlink-turnstile-subject",
      audience: "unlink-turnstile-audience", verification_authority: "verified-ceremony",
      verified_at: Time.current, state: "account_deleted",
    )
    headers = as_user_headers(@client, host: @host, select_available_app_persona: false)
    Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).each { |key, value| cookies[key] = value }
    StepUpEvidenceResolver.stub(:call, Object.new) { get(edit_base_app_identity_social_path("apple", ri: "jp")) }

    assert_response :success
    assert_equal "execute", inertia_props.dig("form", "turnstile", "mode")
    path = base_app_identity_social_path("apple", ri: "jp")
    unlinked =
      -> {
        ClientChronicle.where(subject_id: @client.id.to_s, event_id: ClientChronicleEvent::SOCIAL_UNLINKED).count
      }

    TurnstileVerifierStub.challenge_enabled = true
    StepUpEvidenceResolver.stub(:call, Object.new) do
      StepUpEvidenceVerifier.stub(:call, true) do
        TurnstileVerifierStub.challenge_response = { "success" => false }
        assert_no_difference [-> { ClientSocialAuditOutbox.count }, unlinked] do
          delete(path)
        end

        assert_response :unprocessable_content
        assert_equal I18n.t("turnstile_error"), inertia_props.fetch("error")
        assert_nil binding.reload.released_at

        # The operation owns its transactions (covered by base_app_social_unlink_operation_test.rb);
        # here only its outcome matters: the activity is written for :unlinked and for nothing else.
        TurnstileVerifierStub.challenge_response = { "success" => true }

        BaseAppSocialUnlinkOperation.stub(:call, :blocked) do
          assert_no_difference unlinked do
            delete(path)
          end
        end

        assert_response :unprocessable_content

        BaseAppSocialUnlinkOperation.stub(:call, :unlinked) do
          assert_difference unlinked, 1 do
            delete(path)
          end
        end

        assert_response :see_other
      end
    end
  ensure
    TurnstileVerifierStub.challenge_enabled = false
    TurnstileVerifierStub.challenge_response = nil
  end
end

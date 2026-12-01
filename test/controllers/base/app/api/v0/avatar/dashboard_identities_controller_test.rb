# frozen_string_literal: true

require "test_helper"

class Base::App::Api::V0::Avatar::DashboardIdentitiesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! @host
    https!
    @actor = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    @other_actor = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    BaseSelectorBootstrapAuthority.call(surface: :app, principal: @actor)
    BaseSelectorBootstrapAuthority.call(surface: :app, principal: @other_actor)
    rp_cell = RpCellBinding.fetch("rp_base_app")
    visa_issuer = Oidc::AcmeServiceOrigin.from_configured_host(
      Rails.configuration.x.boot_config.fetch(:hosts).visa_service.host, default_scheme: "https",
    ).origin
    id_token_jti_digest = Digest::SHA256.hexdigest("base-app-api-test-id-token")
    callback = RpCallbackCommitter.call(
      cell: rp_cell,
      issuer: visa_issuer,
      subject: OidcSubject.for(@actor, resource_type: "client"),
      sid: "base-app-api-test-sid",
      absolute_expires_at: 1.hour.from_now,
      id_token_jti_digest:,
      id_token_expires_at: 2.minutes.from_now,
      authentication_evidence: {
        "acr" => "urn:umaxica:base:normal",
        "amr" => ["pwd"],
        "auth_time" => Time.current.to_i,
        "id_token_jti_digest" => id_token_jti_digest,
      },
    )

    assert_predicate callback, :success?
    @rp_session = callback.session
    @rp_session.update!(visa_status_valid_until: @rp_session.class.database_now + 300.seconds)
    @own = BaseSwitcherAuthority.new(surface: :app, principal: @actor).selectable_candidates.first.fetch(:public)
    @foreign = BaseSwitcherAuthority.new(
      surface: :app,
      principal: @other_actor,
    ).selectable_candidates.first.fetch(:public)
  end

  test "a Governance bearer resolves its active RP session and still refuses a foreign persona" do
    before_actor = @actor.reload.attributes
    before_avatars = Avatar.count
    before_assignments = AvatarAssignment.count
    path = "/api/v0/avatar/app/dashboard-identity"
    token = BaseApiAuthorityTokenIssuer.issue(rp_session: @rp_session)
    [[@own, :ok], [@foreign, :forbidden]].each do |selection, expected_response|
      get path, params: { persona: selection.fetch(:persona_public_id),
                          organization_public_id: selection.fetch(:organization_public_id),
                          organization_unit_public_id: selection.fetch(:organization_unit_public_id),
                          avatar_public_id: selection.fetch(:avatar_public_id), },
                headers: { "Authorization" => "Bearer #{token}" }

      assert_response expected_response
      assert_includes response.headers.fetch("Cache-Control"), "no-store"
      assert_equal before_actor, @actor.reload.attributes
      assert_equal before_avatars, Avatar.count
      assert_equal before_assignments, AvatarAssignment.count
    end
  end

  test "an already-issued Base API bearer is refused immediately after its canonical Client is locked" do
    [OperatorStatus, OperatorMfaStatus, OperatorVisibility].each(&:ensure_defaults!)
    OperatorSecurityMode.find_or_create_by!(id: SecurityModeConfigurable::ADVANCED)
    operator = Operator.create!(security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE)
    token = BaseApiAuthorityTokenIssuer.issue(rp_session: @rp_session)

    assert_raises(AccessOpDataUnavailableError) do
      AdministrativeAccessLock.lock!(account: @actor, operator:, reason_code: "security_incident")
    end

    get "/api/v0/avatar/app/dashboard-identity", headers: { "Authorization" => "Bearer #{token}" }

    assert_response :forbidden
    assert_equal({ "error" => "forbidden" }, response.parsed_body)
    assert_includes response.headers.fetch("Cache-Control"), "no-store"
  end

  test "expired Visa confirmation refuses protected reads and writes while Visa is unavailable" do
    @rp_session.update!(visa_status_valid_until: @rp_session.class.database_now)
    token = BaseApiAuthorityTokenIssuer.issue(rp_session: @rp_session)
    issuer = @rp_session.op_session_binding.issuer
    origin = Oidc::AcmeServiceOrigin.from(issuer, default_scheme: "https")
    visa = BaseFapiVisaClient.new(origin:, realm: :app)
    unexpected_status = ->(**) { flunk("expired session attempted to recheck Visa status") }

    headers = { "Authorization" => "Bearer #{token}" }
    visa.stub(:refresh, unexpected_status) do
      BaseFapiVisaClient.stub(:new, visa) do
        get("/api/v0/avatar/app/dashboard-identity", headers:)

        assert_response :unauthorized
        assert_includes response.headers.fetch("Cache-Control"), "no-store"

        BaseSwitcherAuthority.stub(:switch, ->(**) { flunk("expired session reached the write action") }) do
          put "/api/v0/avatar/app/switcher", params: @own, headers:, as: :json

          assert_response :unauthorized
          assert_includes response.headers.fetch("Cache-Control"), "no-store"
        end
      end
    end
  end

  test "missing or malformed Governance bearers never become an owner identity" do
    path = "/api/v0/avatar/app/dashboard-identity"
    [{}, { "Authorization" => "Bearer invalid" }, { "Authorization" => "Basic credentials" }].each do |headers|
      get path, headers: headers

      assert_response :unauthorized
      assert_equal({ "error" => "invalid_token" }, response.parsed_body)
      assert_includes response.headers.fetch("Cache-Control"), "no-store"
      assert_not response.parsed_body.key?("display_name")
    end
  end
end

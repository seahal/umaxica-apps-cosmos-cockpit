# frozen_string_literal: true

require "test_helper"

class Base::App::RpSelectorFlowTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  setup do
    @actor = create_actor
    @host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! @host
    https!
    @cell = RpCellBinding.for_client("base-app-ww")
    visa_origin = Oidc::AcmeServiceOrigin.from_configured_host(
      Rails.configuration.x.boot_config.fetch(:hosts).visa_service.host, default_scheme: "https",
    )
    @issuer = visa_origin.origin
    @subject = OidcSubject.for(@actor, resource_type: "client")
    @sid = SecureRandom.uuid
    enrollment = seed_rp_cell_session(
      cell: @cell,
      issuer: @issuer,
      subject: @subject,
      sid: @sid,
      absolute_expires_at: 1.hour.from_now,
    )

    @rp_session = enrollment
    @rp_session.update!(visa_status_valid_until: 3.minutes.from_now)
    cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = @rp_session.public_id
  end

  test "RP session selects its single candidate before reporting the dashboard owner dependency" do
    with_rp_app_request do
      get "/dashboard?ri=jp"

      assert_redirected_to "/selector?ri=jp"

      get "/selector?ri=jp"

      assert_redirected_to "/dashboard?ri=jp"
      candidate = BaseSelectorAuthority.new(
        surface: :app,
        principal: @actor,
        session: @rp_session,
      ).selectable_candidates.fetch(0).fetch(:public)

      selection = RpBaseAppSessionSelection.find_by!(rp_session_id: @rp_session.id)

      assert_equal candidate.fetch(:persona_public_id), selection.persona_public_id

      unavailable = AvatarAuthorityClient::Result.new(status: :dependency, data: nil, errors: {})
      AvatarAuthorityClient.stub(:new, Struct.new(:dashboard_identity).new(unavailable)) do
        get "/dashboard?ri=jp"
      end

      assert_response :service_unavailable
      assert_includes response.headers["Cache-Control"], "no-store"
      assert_equal candidate.fetch(:persona_public_id), selection.reload.persona_public_id
      assert_equal 1, RpBaseAppSession.where(op_session_binding_id: @rp_session.op_session_binding_id).count
    end
  end

  test "dashboard links to Persona and Avatar directories and groups development links separately" do
    with_rp_app_request do
      get "/avatars?ri=jp"

      assert_redirected_to "/selector?ri=jp"
      get "/selector?ri=jp"

      assert_redirected_to "/dashboard?ri=jp"
      identity = AvatarAuthorityClient::Result.new(
        status: :ok, data: { "display_name" => "Example", "image_version" => "1" }, errors: {},
      )
      AvatarAuthorityClient.stub(:new, Struct.new(:dashboard_identity).new(identity)) do
        get "/dashboard?ri=jp"
      end

      assert_response :success
      props = inertia_props
      menu = props.fetch("menu")
      sections = props.fetch("sections")
      primary_heading = I18n.t("base.shared.dashboard.sections.primary_links")
      development_heading = I18n.t("base.shared.dashboard.sections.development_links")
      primary = sections.find { |section| section.fetch("heading") == primary_heading }
      development = sections.find { |section| section.fetch("heading") == development_heading }

      assert_equal "Example", menu.dig("current_identity", "display_name")
      assert_equal base_app_dashboard_avatar_image_path(v: "1"), menu.dig("current_identity", "avatar_image", "src")
      assert_equal(
        [base_app_identity_experience_path(ri: "jp"), base_app_identity_switcher_path(ri: "jp")],
        menu.fetch("items").pluck("href"),
      )
      assert_equal [base_app_sessions_path(ri: "jp"), base_app_identity_path(ri: "jp")],
                   primary.fetch("items").pluck("href").first(2)
      assert_includes primary.fetch("items").pluck("href"), base_app_avatars_path(ri: "jp")
      assert_equal(
        [{ "label" => I18n.t("base.shared.dashboard.links.persona"),
           "href" => base_app_personas_path(ri: "jp"), }],
        primary.fetch("items").select { |item| item.fetch("href") == base_app_personas_path(ri: "jp") },
      )
      assert_equal(
        [base_app_dashboard_path(ri: "jp"), base_app_pwa_offline_path(ri: "jp")],
        development.fetch("items").pluck("href"),
      )
      assert_empty primary.fetch("items").pluck("href") & development.fetch("items").pluck("href")

      get base_app_avatars_path(ri: "jp")

      assert_response :success
      assert_equal "base/app/avatars/index", inertia_component
      avatar = inertia_props.fetch("entries").sole

      assert_equal "Default Avatar", avatar.fetch("label")
      assert_equal base_app_avatar_path(avatar.fetch("public_id"), ri: "jp"), avatar.fetch("href")

      get avatar.fetch("href")

      assert_response :success
      assert_equal "base/app/avatars/show", inertia_component
      assert_equal "Default Avatar", inertia_props.fetch("title")

      get base_app_avatar_path("unknown", ri: "jp")

      assert_response :not_found
    end
  end

  test "RP selector refuses a persona owned by another actor" do
    other_actor = create_actor
    BaseSelectorBootstrapAuthority.call(surface: :app, principal: @actor)
    other_bootstrap = BaseSelectorBootstrapAuthority.call(surface: :app, principal: other_actor)
    other_candidate = BaseSelectorAuthority.new(
      surface: :app,
      principal: other_actor,
      session: nil,
    ).selectable_candidates.fetch(0).fetch(:public)

    with_rp_app_request do
      patch "/selector?ri=jp", params: other_candidate, as: :json

      assert_response :unprocessable_content
      assert_equal "invalid_selection", response.parsed_body.fetch("status")
      assert_not RpBaseAppSessionSelection.exists?(rp_session_id: @rp_session.id)
      assert_equal other_bootstrap.account.public_id, other_candidate.fetch(:persona_public_id)
    end
  end

  test "RP selector accepts the legacy persona key and rejects conflicting keys without storing selection" do
    candidate = BaseSelectorAuthority.new(
      surface: :app, principal: @actor, session: @rp_session,
    ).selectable_candidates.fetch(0).fetch(:public)
    legacy = candidate.except(:persona_public_id).merge(account_public_id: candidate.fetch(:persona_public_id))

    with_rp_app_request do
      patch "/selector?ri=jp", params: legacy.merge(persona_public_id: "different"), as: :json

      assert_response :bad_request
      assert_not RpBaseAppSessionSelection.exists?(rp_session_id: @rp_session.id)

      patch "/selector?ri=jp", params: legacy, as: :json

      assert_response :success
      selection = RpBaseAppSessionSelection.find_by!(rp_session_id: @rp_session.id)

      assert_equal legacy.fetch(:account_public_id), selection.persona_public_id
    end
  end

  test "RP switcher reads and writes the same local session selection" do
    with_rp_app_request do
      get "/selector?ri=jp"

      assert_redirected_to "/dashboard?ri=jp"
      candidate = BaseSelectorAuthority.new(
        surface: :app, principal: @actor, session: @rp_session,
      ).selectable_candidates.fetch(0).fetch(:public)
      selection = RpBaseAppSessionSelection.find_by!(rp_session_id: @rp_session.id)

      assert_equal candidate.fetch(:persona_public_id), selection.persona_public_id

      get "/identity/switcher?ri=jp", as: :json

      assert_response :success
      assert_equal candidate.fetch(:persona_public_id), response.parsed_body.dig("current", "persona_public_id")

      patch "/identity/switcher?ri=jp", params: {
        persona_public_id: candidate.fetch(:persona_public_id),
        organization_public_id: candidate.fetch(:organization_public_id),
        organization_unit_public_id: candidate.fetch(:organization_unit_public_id),
        avatar_public_id: candidate.fetch(:avatar_public_id),
      }, as: :json

      assert_response :success
      assert_equal "switched", response.parsed_body.fetch("status")
      assert_equal selection.id, RpBaseAppSessionSelection.find_by!(rp_session_id: @rp_session.id).id
      assert_equal 1, RpBaseAppSession.where(op_session_binding_id: @rp_session.op_session_binding_id).count
    end
  end

  private

  def create_actor
    Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
  end

  def with_rp_app_request
    RuntimeRole.stub(:current, "rp-base-app-ww") do
      RuntimeRole.stub(:rp_browser_admission_open?, true) do
        OrgAdminAuthorityClient.stub(:new, ->(**) { flunk("APP selector must not consult the OP root") }) do
          yield
        end
      end
    end
  end
end

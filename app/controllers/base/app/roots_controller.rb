# typed: false
# frozen_string_literal: true

module Base
  module App
    class RootsController < Base::App::ApplicationController
      include ::SurfaceInertiaPage

      AUTHENTICATION_MODE = :private

      layout "base/app/inertia"
      inertia_share chrome: -> { surface_chrome }
      inertia_share clear_history: -> { session[:inertia_clear_history] == true }

      public

      def show
        response.headers["Cache-Control"] = "private, no-store"
        authorize!(current_client, to: :show?)
        return unless require_selected_actor_context_for_dashboard!

        render inertia: "base/app/dashboards/show", props: dashboard_page_props,
               clear_history: session[:inertia_clear_history] == true
      end

      private

      # JSON keeps its existing in-request context; browser pages use the shared redirect.
      def set_region
        return super unless request.format.json?

        params[:ri] = normalized_param_ri.presence || get_region
      end

      def require_selected_actor_context_for_dashboard!
        return true if Actor.selection.selected?

        if request.format.json?
          render json: { status: "selection_required", next: base_app_selector_path(ri: params[:ri]) },
                 status: :forbidden
        else
          redirect_to(base_app_selector_path(ri: params[:ri]))
        end
        false
      end

      def dashboard_page_props
        {
          title: t("base.shared.dashboard.title"),
          menu: {
            heading: t("base.shared.dashboard.sections.menu_links"),
            current_identity: dashboard_current_identity,
            items: menu_links,
          },
          sections: [
            { heading: t("base.shared.dashboard.sections.primary_links"), items: primary_links },
            { heading: t("base.shared.dashboard.sections.development_links"), items: development_links },
          ],
        }
      end

      # R5-WU14: persona display name and Avatar image version come from their owner over HTTPS.
      def dashboard_current_identity
        result = AvatarAuthorityClient.new(
          surface: "app",
          rp_session: browser_rp_access_state.rp_session,
          persona: Actor.selection.persona_public_id,
          selection: Actor.selection,
        ).dashboard_identity
        raise ActiveRecord::RecordNotFound, "selected app Persona is not available to this principal" if
          result.status == :not_found
        raise AccessOpDataUnavailableError unless result.ok?

        {
          display_name: result.data.fetch("display_name"),
          avatar_image: { src: base_app_dashboard_avatar_image_path(v: result.data.fetch("image_version")) },
        }
      end

      def menu_links
        [
          {
            label: t("base.app.navigation.display_preferences"),
            href: base_app_identity_experience_path(ri: params[:ri]),
          },
          { label: t("base.shared.dashboard.links.switcher"), href: base_app_identity_switcher_path(ri: params[:ri]) },
        ]
      end

      def primary_links
        [
          { label: t("base.shared.identity.links.sessions"), href: base_app_sessions_path(ri: params[:ri]) },
          { label: t("base.shared.dashboard.links.identity"), href: base_app_identity_path(ri: params[:ri]) },
          { label: t("base.shared.dashboard.links.avatar"), href: base_app_avatars_path(ri: params[:ri]) },
          { label: t("base.shared.dashboard.links.persona"), href: base_app_personas_path(ri: params[:ri]) },
          { label: t("base.shared.dashboard.links.organization"), href: base_app_organizations_path(ri: params[:ri]) },
          { label: t("base.shared.dashboard.links.billings"), href: base_app_billings_path(ri: params[:ri]) },
        ]
      end

      def development_links
        [
          { label: t("base.shared.dashboard.links.root"), href: base_app_dashboard_path(ri: params[:ri]) },
          { label: t("base.shared.dashboard.links.offline"), href: base_app_pwa_offline_path(ri: params[:ri]) },
        ]
      end
    end
  end
end

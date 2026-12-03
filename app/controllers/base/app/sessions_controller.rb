# typed: false
# frozen_string_literal: true

module Base
  module App
    class SessionsController < Base::App::ApplicationController
      include ::SurfaceInertiaPage

      AUTHENTICATION_MODE = :private

      layout "base/app/inertia"
      inertia_share chrome: -> { surface_chrome }
      inertia_share clear_history: -> { session[:inertia_clear_history] == true }

      declare_authentication_mode! :private

      public

      def index
        authorize!(current_client, to: :show?)
        render inertia: true, props: {
          title: t("base.shared.identity.sessions.title"),
          links: [
            {
              label: t("base.app.identity.sessions.inventory"),
              href: base_app_identity_sessions_path(ri: params[:ri]),
            },
            {
              label: t("base.shared.identity.links.standing"),
              href: base_app_identity_standing_path(ri: params[:ri]),
            },
          ],
          up_link: dashboard_up_link,
        }
      end
    end
  end
end

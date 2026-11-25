# typed: false
# frozen_string_literal: true

module Base
  module App
    class AvatarsController < Base::App::FullAccessController
      include ::SurfaceInertiaPage

      AUTHENTICATION_MODE = :private
      declare_authentication_mode! :private

      layout "base/app/inertia"
      inertia_share chrome: -> { surface_chrome }
      inertia_share clear_history: -> { session[:inertia_clear_history] == true }

      before_action :validate_selected_context!

      public

      def index
        authorize!(::Avatar, to: :index?)

        render inertia: true, props: {
          title: t(".title"),
          empty: t(".empty"),
          entries: switcher_authority.available_avatars.map { |avatar|
            {
              public_id: avatar.public_id,
              label: avatar_name(avatar),
              href: base_app_avatar_path(avatar.public_id, ri: params[:ri]),
            }
          },
          up_link: dashboard_up_link,
        }
      end

      def show
        avatar = switcher_authority.find_avatar(params.expect(:id)) || raise(ActiveRecord::RecordNotFound)
        authorize!(avatar, to: :show?)
        render inertia: true, props: {
          title: avatar_name(avatar),
          handle: Handle.find_by(id: avatar.active_handle_id)&.handle,
          up_link: { label: t("actions.up"), href: base_app_avatars_path(ri: params[:ri]) },
        }
      end

      private

      def switcher_authority
        @switcher_authority ||= BaseSwitcherAuthority.new(
          surface: :app, principal: current_client, session: browser_rp_access_state.rp_session,
        )
      end

      def validate_selected_context!
        response.headers["Cache-Control"] = "private, no-store"
        selection = Actor.selection
        candidate = switcher_authority.candidate_for_public_ids(
          account_public_id: selection.account_public_id,
          organization_public_id: selection.collective_public_id,
          organization_unit_public_id: selection.collective_unit_public_id,
          avatar_public_id: selection.avatar_public_id,
        )
        raise ActiveRecord::RecordNotFound, "selected context is not available to this principal" unless candidate
      end

      def avatar_name(avatar)
        moniker = avatar.current_avatar_moniker || raise(ActiveRecord::RecordNotFound)
        moniker.moniker
      end
    end
  end
end

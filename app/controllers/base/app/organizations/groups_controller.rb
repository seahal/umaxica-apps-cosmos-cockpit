# typed: false
# frozen_string_literal: true

module Base
  module App
    module Organizations
      class GroupsController < Base::App::FullAccessController
        include ::SurfaceInertiaPage

        AUTHENTICATION_MODE = :private
        declare_authentication_mode! :private

        layout "base/app/inertia"
        inertia_share chrome: -> { surface_chrome }
        inertia_share clear_history: -> { session[:inertia_clear_history] == true }

        verify_authorized_scoped only: %i(index show)

        before_action :authorize_organization!

        public

        def index
          render inertia: "base/app/groups/index", props: {
            title: t("base.app.navigation.groups"),
            empty_message: t("base.app.navigation.groups_empty"),
            up_link: {
              label: t("actions.up"),
              href: base_app_organization_path(@organization.public_id, ri: params[:ri]),
            },
            groups: organization_groups.order(:created_at, :id).map { |group| group_link(group) },
          }
        end

        def show
          group = organization_groups.find_by!(public_id: params.expect(:id))
          authorize!(group, to: :show?)

          respond_to do |format|
            format.html do
              render inertia: true, props: {
                title: group.name,
                members_label: t("base.app.navigation.group_avatars"),
                empty_message: t("base.app.navigation.group_avatars_empty"),
                up_link: { label: t("actions.up"), href: organization_groups_path },
                avatars: visible_avatars(group),
              }
            end
          end
        end

        private

        def authorize_organization!
          response.headers["Cache-Control"] = "private, no-store"
          authority = BaseSwitcherAuthority.new(
            surface: :app, principal: current_client, session: browser_rp_access_state.rp_session,
          )
          selection = Actor.selection
          candidate = authority.candidate_for_public_ids(
            account_public_id: selection.account_public_id,
            organization_public_id: selection.collective_public_id,
            organization_unit_public_id: selection.collective_unit_public_id,
            avatar_public_id: selection.avatar_public_id,
          )
          raise ActiveRecord::RecordNotFound, "selected context is not available to this principal" unless candidate

          @organization = authority.find_organization(params.expect(:organization_id)) ||
            raise(ActiveRecord::RecordNotFound)
          authorize!(@organization, to: :show?, with: OrganizationPolicy)
          authorize!(@organization, to: :index_organization?, with: AvatarGroupPolicy)
        end

        def organization_groups
          authorized_scope(
            AvatarGroup.all, as: :organization, scope_options: { organization: @organization },
          )
        end

        def organization_groups_path
          base_app_organization_groups_path(@organization.public_id, ri: params[:ri])
        end

        def visible_avatars(group)
          owned_avatars = AvatarOwnershipPeriodSource.relation_for(
            Avatar.all, surface: :app, collective_public_id: @organization.public_id,
          )
          group.group_avatar_memberships.active.ordered
            .where(avatar_id: owned_avatars.select(:id)).includes(avatar: :current_avatar_moniker)
            .filter_map do |membership|
              avatar = membership.avatar
              next unless allowed_to?(:show?, avatar)

              moniker = avatar.current_avatar_moniker || raise(ActiveRecord::RecordNotFound)
              { public_id: avatar.public_id, name: moniker.moniker }
            end
        end

        def group_link(group)
          {
            public_id: group.public_id,
            name: group.name,
            href: base_app_organization_group_path(@organization.public_id, group.public_id, ri: params[:ri]),
          }
        end
      end
    end
  end
end

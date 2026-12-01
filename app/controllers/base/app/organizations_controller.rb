# typed: false
# frozen_string_literal: true

module Base
  module App
    # Organization entity management for the app surface. Plural CRUD over the organizations the
    # signed-in client has a membership in; changing the *current* organization is the switcher's
    # job. Requires a selected actor context (FullAccessController).
    class OrganizationsController < Base::App::FullAccessController
      include ::SurfaceInertiaPage

      AUTHENTICATION_MODE = :private
      declare_authentication_mode! :private

      layout "base/app/inertia"
      inertia_share chrome: -> { surface_chrome }
      inertia_share clear_history: -> { session[:inertia_clear_history] == true }

      public

      # Listed in-request from the verified RP session (adr/governance-in-request-authorization.md).
      def index
        authorize!(current_client, to: :show?)

        render inertia: true, props: {
          title: "Organizations",
          body: "organizations",
          empty: "None available",
          entries: switcher_authority.available_organizations.map { |row| serialize_organization(row) },
          create_action: { label: "Create Organization" },
          up_link: dashboard_up_link,
        }
      end

      def show
        organization = switcher_authority.find_organization(params.expect(:id)) || raise(ActiveRecord::RecordNotFound)
        authorize!(organization, to: :show?, with: OrganizationPolicy)

        render inertia: true, props: {
          title: organization.name,
          body: t("base.app.navigation.organization_description"),
          up_link: { label: t("actions.up"), href: base_app_organizations_path(ri: params[:ri]) },
          links: organization_group_links(organization) + organization_membership_links(organization),
        }
      end

      private

      def switcher_authority
        @switcher_authority ||= BaseSwitcherAuthority.new(
          surface: :app, principal: current_client, session: browser_rp_access_state.rp_session,
        )
      end

      def organization_group_links(organization)
        return [] unless allowed_to?(:index_organization?, organization, with: AvatarGroupPolicy)

        [{ label: t("base.app.navigation.groups"),
           href: base_app_organization_groups_path(organization.public_id, ri: params[:ri]), }]
      end

      def organization_membership_links(organization)
        return [] unless allowed_to?(:index?, organization, with: OrganizationMembershipPolicy)

        [{ label: t("base.app.navigation.memberships"),
           href: base_app_organization_memberships_path(organization.public_id, ri: params[:ri]), }]
      end

      def serialize_organization(organization)
        { public_id: organization.public_id,
          label: organization.name,
          href: base_app_organization_path(organization.public_id, ri: params[:ri]), }
      end
    end
  end
end

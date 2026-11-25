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
          entries: switcher_authority.available_organizations.map { |row| serialize_organization(row.public_id) },
          create_action: { label: "Create Organization" },
          up_link: dashboard_up_link,
        }
      end

      def show
        organization = switcher_authority.find_organization(params.expect(:id)) || raise(ActiveRecord::RecordNotFound)
        authorize!(organization, to: :show?, with: OrganizationPolicy)

        render inertia: true, props: {
          title: "Organization",
          body: "organization",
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

        org_ref = organization.public_id
        links = [{ label: t("base.app.navigation.memberships"),
                   href: base_app_organization_memberships_path(org_ref, ri: params[:ri]), }]
        if allowed_to?(:new?, organization, with: OrganizationMembershipPolicy)
          links << { label: t("base.app.navigation.new_membership"),
                     href: new_base_app_organization_membership_path(org_ref, ri: params[:ri]), }
        end
        organization.persona_memberships.order(:id).each do |row|
          next unless allowed_to?(:show?, row, with: OrganizationMembershipPolicy)

          id = row.id
          links << { label: t("base.app.navigation.membership", id:),
                     href: base_app_organization_membership_path(org_ref, id, ri: params[:ri]), }
          next unless allowed_to?(:edit?, row, with: OrganizationMembershipPolicy)

          links << { label: t("base.app.navigation.edit_membership", id:),
                     href: edit_base_app_organization_membership_path(org_ref, id, ri: params[:ri]), }
        end
        links
      end

      def serialize_organization(public_id)
        { public_id:, label: public_id, href: base_app_organization_path(public_id, ri: params[:ri]) }
      end
    end
  end
end

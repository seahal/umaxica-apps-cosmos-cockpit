# typed: false
# frozen_string_literal: true

module Base
  module App
    module Organizations
      class MembershipsController < Base::App::FullAccessController
        include ::SurfaceInertiaPage

        include ::BaseMembershipRelay

        AUTHENTICATION_MODE = :private
        declare_authentication_mode! :private

        MEMBERSHIP_SURFACE = "app"

        layout "base/app/inertia"
        inertia_share chrome: -> { surface_chrome }
        inertia_share clear_history: -> { session[:inertia_clear_history] == true }

        public

        def index
          organization = readable_organization
          authorize!(organization, to: :index?, with: OrganizationMembershipPolicy)

          respond_to do |format|
            format.json { render json: [] }
            format.html { render inertia: true, props: membership_index_props(organization) }
          end
        end

        def show
          organization = readable_organization
          membership = organization.persona_memberships.find(membership_id)
          authorize!(membership, to: :show?, with: OrganizationMembershipPolicy)

          respond_to do |format|
            format.json { render json: {} }
            format.html do
              render inertia: true, props: {
                title: membership.enterprise_unit.name,
                body: t("base.app.navigation.membership_detail_description", organization: organization.name),
                up_link: membership_index_link,
              }
            end
          end
        end

        def new
          return unless decide!("new?")

          render inertia: true, props: {
            title: t("base.app.navigation.new_membership"),
            body: t("base.app.navigation.membership_unavailable"),
            up_link: membership_index_link,
          }
        end

        def edit
          return unless decide!("edit?", id: membership_id)

          render inertia: true, props: {
            title: t("base.app.navigation.edit_membership", id: membership_id),
            body: t("base.app.navigation.membership_unavailable"),
            up_link: {
              label: t("actions.up"),
              href: base_app_organization_membership_path(org_ref, membership_id, ri: params[:ri]),
            },
          }
        end

        def create
          head(:unprocessable_content) if decide!("create?")
        end

        def update
          head(:unprocessable_content) if decide!("update?", id: membership_id)
        end

        def destroy
          head(:no_content) if decide!("destroy?", id: membership_id)
        end

        private

        def org_ref = params.expect(:organization_id)

        def membership_id = params.expect(:id)

        def decide!(rule, id: nil)
          membership_result!(membership_authority.authorization(org_ref, rule, id:))
        end

        def membership_index_link
          { label: t("actions.up"), href: base_app_organization_memberships_path(org_ref, ri: params[:ri]) }
        end

        def readable_organization
          authority = BaseSwitcherAuthority.new(
            surface: :app, principal: current_client, session: browser_rp_access_state.rp_session,
          )
          selection = Actor.selection
          candidate = authority.candidate_for_public_ids(
            persona_public_id: selection.persona_public_id,
            organization_public_id: selection.collective_public_id,
            organization_unit_public_id: selection.collective_unit_public_id,
            avatar_public_id: selection.avatar_public_id,
          )
          raise ActiveRecord::RecordNotFound, "selected context is not available to this principal" unless candidate

          organization = authority.find_organization(org_ref) || raise(ActiveRecord::RecordNotFound)
          authorize!(organization, to: :show?, with: OrganizationPolicy)
          organization
        end

        def membership_index_props(organization)
          entries =
            organization.persona_memberships.joins(persona: :client_identity)
              .where(client_identities: { source_record_id: current_client.id })
              .includes(:enterprise_unit).order(:id).filter_map do |membership|
              next unless allowed_to?(:show?, membership, with: OrganizationMembershipPolicy)

              { public_id: membership.id.to_s,
                label: membership.enterprise_unit.name,
                href: base_app_organization_membership_path(org_ref, membership.id, ri: params[:ri]), }
            end

          {
            title: t("base.app.navigation.memberships"),
            body: organization.name,
            empty: t("base.app.navigation.memberships_empty"),
            up_link: { label: t("actions.up"), href: base_app_organization_path(org_ref, ri: params[:ri]) },
            entries:,
          }
        end
      end
    end
  end
end

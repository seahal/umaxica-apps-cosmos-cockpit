# typed: false
# frozen_string_literal: true

module Base
  module Org
    class OrganizationsController < Base::Org::ApplicationController
      include ::SurfaceInertiaPage

      AUTHENTICATION_MODE = :private
      declare_authentication_mode! :private

      layout "base/org/inertia"
      inertia_share chrome: -> { surface_chrome }
      inertia_share clear_history: -> { session[:inertia_clear_history] == true }

      public

      # Authorized in-request from the verified RP session (adr/governance-in-request-authorization.md).
      def index
        authorize!(current_operator, to: :show?)

        render inertia: true, props: { title: "Organizations", body: "organizations", up_link: dashboard_up_link }
      end

      def show
        organization = switcher_authority.find_organization(params.expect(:id)) || raise(ActiveRecord::RecordNotFound)
        authorize!(organization, to: :show?, with: OrganizationPolicy)

        render inertia: true, props: { title: "Organization", body: "organization" }
      end

      private

      def switcher_authority
        @switcher_authority ||= BaseSwitcherAuthority.new(
          surface: :org, principal: current_operator, session: browser_rp_access_state.rp_session,
        )
      end
    end
  end
end

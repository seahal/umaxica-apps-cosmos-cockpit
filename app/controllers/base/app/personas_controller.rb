# typed: false
# frozen_string_literal: true

module Base
  module App
    # Persona directory for the app surface. Lists the personas the
    # signed-in client may act as; changing the *current* persona is the switcher's job, not this
    # controller's. Requires a selected actor context (FullAccessController).
    class PersonasController < Base::App::FullAccessController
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
          title: "Personas",
          body: "persona",
          empty: "None available",
          entries: switcher_authority.available_personas.map { |persona| serialize_persona(persona.public_id) },
          create_action: { label: "Create Persona" },
          up_link: dashboard_up_link,
        }
      end

      def show
        persona = switcher_authority.find_persona(params.expect(:id)) || raise(ActiveRecord::RecordNotFound)
        authorize!(persona, to: :show?, with: PersonaPolicy)

        render inertia: true, props: {
          title: "Persona",
          body: "persona",
          up_link: { label: t("actions.up"), href: base_app_personas_path(ri: params[:ri]) },
        }
      end

      private

      def switcher_authority
        @switcher_authority ||= BaseSwitcherAuthority.new(
          surface: :app, principal: current_client, session: browser_rp_access_state.rp_session,
        )
      end

      def serialize_persona(public_id)
        { public_id:, label: public_id, href: base_app_persona_path(public_id, ri: params[:ri]) }
      end
    end
  end
end

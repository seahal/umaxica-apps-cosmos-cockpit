# typed: false
# frozen_string_literal: true

module Base
  module App
    # Account entity management for the app surface. Plural CRUD over the accounts the
    # signed-in client may act as; changing the *current* account is the switcher's job, not this
    # controller's. Requires a selected actor context (FullAccessController).
    class AccountsController < Base::App::FullAccessController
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
          title: "Accounts",
          body: "account",
          empty: "None available",
          entries: switcher_authority.available_accounts.map { |account| serialize_account(account.public_id) },
          create_action: { label: "Create Account" },
          up_link: dashboard_up_link,
        }
      end

      def show
        account = switcher_authority.find_account(params.expect(:id)) || raise(ActiveRecord::RecordNotFound)
        authorize!(account, to: :show?, with: AccountPolicy)

        render inertia: true, props: {
          title: "Account",
          body: "account",
          up_link: { label: t("actions.up"), href: base_app_accounts_path(ri: params[:ri]) },
        }
      end

      private

      def switcher_authority
        @switcher_authority ||= BaseSwitcherAuthority.new(
          surface: :app, principal: current_client, session: browser_rp_access_state.rp_session,
        )
      end

      def serialize_account(public_id)
        { public_id:, label: public_id, href: base_app_account_path(public_id, ri: params[:ri]) }
      end
    end
  end
end

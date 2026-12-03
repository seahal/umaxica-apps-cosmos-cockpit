# typed: false
# frozen_string_literal: true

module Base
  module App
    class SignOutsController < Base::App::ApplicationController
      include ::SignOutNotice
      include ::OidcRpLogoutLauncher
      include ::BaseSignOutDestination

      AUTHENTICATION_MODE = :open

      declare_authentication_mode! :open
      prepend_before_action :apply_default_no_store
      before_action :authenticate_oidc_rp_session!, only: :create
      after_action :sign_out_notice_cache_headers!, only: %i(show create)

      public

      def show
        complete_oidc_rp_logout!
      end

      def create
        launch_oidc_rp_logout!
      end

      private

      def sign_out_completion_entry_link
        {
          label: t("layouts.shared.account_navigation.sign_up_or_in"),
          href: rp_sign_path(ri: sign_out_region),
        }
      end
    end
  end
end

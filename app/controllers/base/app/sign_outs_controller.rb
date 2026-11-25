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
    end
  end
end

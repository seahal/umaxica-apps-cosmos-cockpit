# typed: false
# frozen_string_literal: true

module Base
  module App
    module Sign
      module In
        class BootstrapsController < ::Base::App::ApplicationController
          include ::BasePendingSignInAdmission
          include ::BasePendingSignInBootstrapActions

          AUTHENTICATION_MODE = :open
          declare_authentication_mode! :open

          before_action :require_pending_sign_in, if: :pending_sign_in_read?
        end
      end
    end
  end
end

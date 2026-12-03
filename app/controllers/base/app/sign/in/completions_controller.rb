# typed: false
# frozen_string_literal: true

module Base
  module App
    module Sign
      module In
        class CompletionsController < ::Base::App::ApplicationController
          include ::BasePendingSignInAdmission
          include ::BasePendingSignInCompletionActions

          AUTHENTICATION_MODE = :open
          declare_authentication_mode! :open

          before_action :require_pending_sign_in, if: :pending_sign_in_read?
        end
      end
    end
  end
end

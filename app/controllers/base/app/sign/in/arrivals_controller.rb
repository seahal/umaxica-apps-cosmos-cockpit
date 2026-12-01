# typed: false
# frozen_string_literal: true

module Base
  module App
    module Sign
      module In
        class ArrivalsController < ::Base::App::ApplicationController
          include ::BaseSignInArrival

          AUTHENTICATION_MODE = :private
          declare_authentication_mode! :private

          private

          def sign_in_arrival_realm = :app
        end
      end
    end
  end
end

# typed: false
# frozen_string_literal: true

module Base
  module Org
    module Sign
      module In
        class ArrivalsController < ::Base::Org::ApplicationController
          include ::BaseSignInArrival

          AUTHENTICATION_MODE = :private
          declare_authentication_mode! :private

          private

          def sign_in_arrival_realm = :org
        end
      end
    end
  end
end

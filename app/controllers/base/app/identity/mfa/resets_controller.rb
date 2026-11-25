# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      module Mfa
        class ResetsController < BaseController
          AUTHENTICATION_MODE = :private
          declare_authentication_mode! :private

          public

          def show
            authorize!(current_client, to: :show?)
            render layout: "standalone_ceremony"
          end
        end
      end
    end
  end
end

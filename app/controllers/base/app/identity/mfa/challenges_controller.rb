# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      module Mfa
        class ChallengesController < BaseController
          AUTHENTICATION_MODE = :private
          declare_authentication_mode! :private

          public

          def show
            authorize!(current_client, to: :show?)
            render layout: "standalone_ceremony", locals: {
              advanced: current_client.security_mode_advanced?,
              active_passkey_count: current_client.client_passkeys.active.limit(2).count,
              verified: current_step_up_evidence.present?,
            }
          end
        end
      end
    end
  end
end

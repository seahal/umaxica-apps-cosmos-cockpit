# frozen_string_literal: true

module Base
  module App
    module Identity
      module FirstEnrollments
        class BaseController < Identity::BaseController
          AUTHENTICATION_MODE = :private
          BROWSER_BINDING_KEY = :first_method_enrollment_browser_binding

          declare_authentication_mode! :private
          layout "standalone_ceremony"
          before_action :authorize_enrollment!

          private

          def authorize_enrollment!
            response.set_header("Cache-Control", "private, no-store")
            response.set_header("Referrer-Policy", "no-referrer")
            credential =
              case params.fetch(:kind)
              when "email" then ClientEmail
              when "totp" then ClientTotpCredential
              else raise ActionController::RoutingError, "Unknown registration method"
              end
            authorize!(credential, to: :create?)
          end

          def enrollment_session
            browser_rp_access_state.rp_session
          end

          def eligible_for_first_registration?
            current_client.security_mode_id == SecurityModeConfigurable::NORMAL &&
              StepUpBootstrapEligibilityQuery.for_app_session?(actor: current_client, session: enrollment_session)
          end
        end
      end
    end
  end
end

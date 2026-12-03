# frozen_string_literal: true

module Base
  module App
    module Identity
      module Passkey
        module Enrollment
          class CompletionsController < CredentialEnrollmentController
            AUTHENTICATION_MODE = :private

            declare_authentication_mode! :private

            public

            def show
              authorize!(ClientPasskey, to: :create?)
              # Auth returns here with error=access_denied when the user cancels registration.
              if params[:error] == "access_denied"
                return respond_with_enrollment_location(base_app_identity_passkeys_path(ri: params[:ri]))
              end

              reference = enrollment_result_reference
              return head :bad_request unless reference

              render :show, locals: { reference: }
            end

            def create
              authorize!(ClientPasskey, to: :create?)
              reference = enrollment_result_reference
              return head :bad_request unless reference

              result = RpPasskeyEnrollmentFinalizer.call(
                actor: current_client, session: browser_rp_access_state.rp_session,
                browser_binding: session[EnrollmentsController::BROWSER_BINDING_KEY], reference:,
              )
              return head :forbidden unless result == :completed

              respond_with_enrollment_location(base_app_identity_passkeys_path(ri: params[:ri]))
            end
          end
        end
      end
    end
  end
end

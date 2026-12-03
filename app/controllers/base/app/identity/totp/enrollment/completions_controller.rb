# frozen_string_literal: true

module Base
  module App
    module Identity
      module Totp
        module Enrollment
          class CompletionsController < CredentialEnrollmentController
            AUTHENTICATION_MODE = :private
            declare_authentication_mode! :private

            public

            def show
              authorize!(ClientTotpCredential, to: :create?)
              if params[:error] == "access_denied"
                return redirect_to(base_app_identity_totps_path(ri: params[:ri]), status: :see_other)
              end

              reference = enrollment_result_reference
              return head :bad_request unless reference

              render :show, locals: { reference: }
            end

            def create
              authorize!(ClientTotpCredential, to: :create?)
              completed = RpFirstMethodEnrollment.complete(
                actor: current_client, session: enrollment_session, method: "totp",
                browser_binding: session[EnrollmentsController::BROWSER_BINDING_KEY],
                reference: params[:result_ref],
              )
              return head :forbidden unless completed

              location =
                if completed == "addition"
                  base_app_identity_totps_path(ri: params[:ri])
                else
                  base_app_identity_path(ri: params[:ri])
                end
              respond_with_enrollment_location(location)
            end
          end
        end
      end
    end
  end
end

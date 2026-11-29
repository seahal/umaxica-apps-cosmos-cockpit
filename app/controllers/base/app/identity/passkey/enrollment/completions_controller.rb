# frozen_string_literal: true

module Base
  module App
    module Identity
      module Passkey
        module Enrollment
          class CompletionsController < BaseController
            AUTHENTICATION_MODE = :private

            declare_authentication_mode! :private
            layout "standalone_ceremony"
            before_action :protect_enrollment_response
            after_action :provide_enrollment_destination, only: :create

            public

            def show
              authorize!(ClientPasskey, to: :create?)
              # Auth returns here with error=access_denied when the user cancels registration.
              if params[:error] == "access_denied"
                return redirect_to(base_app_identity_passkeys_path(ri: params[:ri]), status: :see_other)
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

              redirect_to(base_app_identity_passkeys_path(ri: params[:ri]), status: :see_other)
            end

            private

            def enrollment_result_reference
              reference = params[:result_ref]
              reference if reference.is_a?(String) && /\A[0-9a-f]{64}\z/.match?(reference)
            end

            def protect_enrollment_response
              response.set_header("Cache-Control", "private, no-store")
              response.set_header("Referrer-Policy", "no-referrer")
            end

            def provide_enrollment_destination
              return unless request.format.json? && response.status == 303

              location = response.headers.delete("Location")
              response.status = :ok
              response.content_type = "application/json"
              self.response_body = { location: }.to_json
            end
          end
        end
      end
    end
  end
end

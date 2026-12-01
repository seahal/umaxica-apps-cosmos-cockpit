# frozen_string_literal: true

module Base
  module App
    module Identity
      module FirstEnrollments
        class CompletionsController < BaseController
          AUTHENTICATION_MODE = :private
          declare_authentication_mode! :private

          public

          def show
            # Auth returns here with error=access_denied when the user cancels registration.
            if params[:error] == "access_denied"
              return redirect_to(base_app_identity_path(ri: params[:ri]), status: :see_other)
            end

            reference = params[:result_ref]
            return head :bad_request unless reference.is_a?(String) && /\A[0-9a-f]{64}\z/.match?(reference)

            render :show, locals: { reference: }
          end

          def create
            completed = RpFirstMethodEnrollment.complete(
              actor: current_client, session: enrollment_session, method: params.fetch(:kind),
              browser_binding: session[BROWSER_BINDING_KEY], reference: params[:result_ref],
            )
            return head :forbidden unless completed

            location = base_app_identity_path(ri: params[:ri])
            return render json: { location: } if request.format.json?

            redirect_to(location, status: :see_other)
          end
        end
      end
    end
  end
end

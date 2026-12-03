# frozen_string_literal: true

module Base
  module App
    module Identity
      # Shared response and purpose rules for passkey, TOTP and email registration handoffs.
      class CredentialEnrollmentController < BaseController
        AUTHENTICATION_MODE = :private
        declare_authentication_mode! :private
        layout "standalone_ceremony"
        before_action :apply_enrollment_response_headers

        private

        def apply_enrollment_response_headers
          response.set_header("Cache-Control", "private, no-store")
          response.set_header("Referrer-Policy", "same-origin")
        end

        def enrollment_session
          browser_rp_access_state.rp_session
        end

        # Purpose is never taken from the request. Returns "first_method" or "addition", or nil
        # after a refusal has been rendered.
        def resolve_enrollment_purpose!(kind:)
          return if reject_step_up_for_authentication_context! || step_up_session_revoked?

          if available_step_up_methods.empty?
            if kind == "telephone"
              render_enrollment_refusal(telephone_addition_refusal_message)
              return
            end

            if current_client.security_mode_id == SecurityModeConfigurable::NORMAL &&
                StepUpBootstrapEligibilityQuery.for_app_session?(actor: current_client, session: enrollment_session)
              return "first_method"
            end

            render_enrollment_refusal(unavailable_step_up_message(current_client))
            return
          end

          scope = {
            "passkey" => "settings_passkey_add",
            "totp" => "settings_totp_add",
            "email" => "settings_email_add",
            "telephone" => "settings_telephone_add",
          }.fetch(kind)
          return if require_declared_step_up!(scope:) == false

          "addition"
        end

        def telephone_addition_refusal_message
          if current_client.security_mode_id == SecurityModeConfigurable::NORMAL &&
              StepUpBootstrapEligibilityQuery.for_app_session?(actor: current_client, session: enrollment_session)
            return t("auth.step_up.no_available_methods")
          end

          unavailable_step_up_message(current_client)
        end

        def render_enrollment_refusal(message)
          if request.format.json?
            render plain: message, status: :unprocessable_content
            return
          end

          render "base/app/identity/credential_enrollments/unavailable",
                 status: :unprocessable_content, locals: { unavailable_message: message }
        end

        def respond_with_enrollment_location(location)
          if request.format.json?
            render json: { location: }
          elsif location.match?(%r{\Ahttps?://})
            redirect_to_surface_url(location, status: :see_other)
          else
            redirect_to(location, status: :see_other)
          end
        end

        def enrollment_result_reference
          reference = params[:result_ref]
          reference if reference.is_a?(String) && /\A[0-9a-f]{64}\z/.match?(reference)
        end
      end
    end
  end
end

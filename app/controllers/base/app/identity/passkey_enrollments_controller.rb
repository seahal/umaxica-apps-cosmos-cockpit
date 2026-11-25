# frozen_string_literal: true

module Base
  module App
    module Identity
      class PasskeyEnrollmentsController < BaseController
        AUTHENTICATION_MODE = :private
        BROWSER_BINDING_KEY = :base_app_passkey_enrollment_browser_binding

        declare_authentication_mode! :private
        layout "standalone_ceremony"
        before_action :protect_enrollment_response
        after_action :provide_enrollment_destination, only: %i(create complete)

        public

        def new
          authorize!(ClientPasskey, to: :new?)
          if !current_step_up_evidence && available_step_up_methods.empty?
            return if reject_step_up_for_authentication_context! || step_up_session_revoked?

            return render :new, status: :unprocessable_content, locals: { step_up_unavailable: true }
          end
          return if require_step_up!(scope: "settings_passkey") == false

          render :new
        end

        def create
          authorize!(ClientPasskey, to: :create?)
          evidence = current_step_up_evidence
          unless evidence
            return redirect_to(new_base_app_identity_passkey_enrollment_path(ri: params[:ri]), status: :see_other)
          end

          result = RpPasskeyEnrollmentIssuer.call(
            actor: current_client, session: browser_rp_access_state.rp_session,
            evidence:, browser_binding: session[BROWSER_BINDING_KEY] ||= SecureRandom.urlsafe_base64(32),
          )
          case result.status
          when :issued
            query = { attempt_ref: result.reference, ri: params[:ri] }.compact.to_query
            redirect_to_surface_url(
              "#{ClientRegistrationPeerValue.auth_origin}/verification/registration/passkey/new?#{query}",
              status: :see_other,
            )
          when :verification_required
            redirect_to(new_base_app_identity_passkey_enrollment_path(ri: params[:ri]), status: :see_other)
          when :capacity_reached
            render :new, status: :conflict, locals: { capacity_reached: true }
          else
            raise ArgumentError, "Unexpected passkey enrollment outcome"
          end
        end

        def show_completion
          authorize!(ClientPasskey, to: :create?)
          reference = enrollment_result_reference
          return head :bad_request unless reference

          render :completion, locals: { reference: }
        end

        def complete
          authorize!(ClientPasskey, to: :create?)
          reference = enrollment_result_reference
          return head :bad_request unless reference

          result = RpPasskeyEnrollmentFinalizer.call(
            actor: current_client, session: browser_rp_access_state.rp_session,
            browser_binding: session[BROWSER_BINDING_KEY], reference:,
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

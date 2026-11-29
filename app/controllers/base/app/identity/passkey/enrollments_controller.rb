# frozen_string_literal: true

module Base
  module App
    module Identity
      module Passkey
        class EnrollmentsController < BaseController
          AUTHENTICATION_MODE = :private
          BROWSER_BINDING_KEY = :base_app_passkey_enrollment_browser_binding
          ENROLLMENT_TEMPLATE = "base/app/identity/passkey_enrollments/new"

          declare_authentication_mode! :private
          step_up only: %i(new create), scope: "settings_passkey_add", bootstrap: true, at: :action
          layout "standalone_ceremony"
          before_action :protect_enrollment_response
          after_action :provide_enrollment_destination, only: :create

          public

          def new
            authorize!(ClientPasskey, to: :new?)
            return if reject_step_up_for_authentication_context! || step_up_session_revoked?

            if available_step_up_methods.empty?
              return render ENROLLMENT_TEMPLATE if bootstrap_eligible?

              return render_enrollment_unavailable
            end
            return if require_declared_step_up! == false

            render ENROLLMENT_TEMPLATE
          end

          def create
            authorize!(ClientPasskey, to: :create?)
            return if reject_step_up_for_authentication_context! || step_up_session_revoked?

            bootstrap = available_step_up_methods.empty?
            return render_enrollment_unavailable if bootstrap && !bootstrap_eligible?

            evidence = current_step_up_evidence unless bootstrap
            unless bootstrap || evidence
              return if require_declared_step_up! == false

              return head :unauthorized
            end

            result = RpPasskeyEnrollmentIssuer.call(
              actor: current_client, session: browser_rp_access_state.rp_session,
              evidence:, bootstrap:, browser_binding: session[BROWSER_BINDING_KEY] ||= SecureRandom.urlsafe_base64(32),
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
              render ENROLLMENT_TEMPLATE, status: :conflict, locals: { capacity_reached: true }
            else
              raise ArgumentError, "Unexpected passkey enrollment outcome"
            end
          end

          private

          def render_enrollment_unavailable
            render ENROLLMENT_TEMPLATE, status: :unprocessable_content, locals: { step_up_unavailable: true }
          end

          def bootstrap_eligible?
            session = browser_rp_access_state.rp_session
            StepUpBootstrapEligibilityQuery.for_app_session?(actor: current_client, session:)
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

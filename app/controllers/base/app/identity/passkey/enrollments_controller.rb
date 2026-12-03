# frozen_string_literal: true

module Base
  module App
    module Identity
      module Passkey
        class EnrollmentsController < CredentialEnrollmentController
          AUTHENTICATION_MODE = :private
          BROWSER_BINDING_KEY = :base_app_passkey_enrollment_browser_binding
          ENROLLMENT_TEMPLATE = "base/app/identity/passkey_enrollments/new"

          declare_authentication_mode! :private
          step_up only: %i(new create), scope: "settings_passkey_add", bootstrap: true, at: :action

          public

          def new
            authorize!(ClientPasskey, to: :new?)
            purpose = resolve_enrollment_purpose!(kind: "passkey")
            return unless purpose

            render ENROLLMENT_TEMPLATE
          end

          def create
            authorize!(ClientPasskey, to: :create?)
            purpose = resolve_enrollment_purpose!(kind: "passkey")
            return unless purpose

            bootstrap = purpose == "first_method"
            result = RpPasskeyEnrollmentIssuer.call(
              actor: current_client, session: enrollment_session,
              evidence: (bootstrap ? nil : current_step_up_evidence),
              bootstrap:, browser_binding: session[BROWSER_BINDING_KEY] ||= SecureRandom.urlsafe_base64(32),
            )
            case result.status
            when :issued
              query = { attempt_ref: result.reference, ri: params[:ri] }.compact.to_query
              respond_with_enrollment_location(
                "#{ClientRegistrationPeerValue.auth_origin}/verification/registration/passkey/new?#{query}",
              )
            when :verification_required
              respond_with_enrollment_location(new_base_app_identity_passkey_enrollment_path(ri: params[:ri]))
            when :capacity_reached
              render ENROLLMENT_TEMPLATE, status: :conflict, locals: { capacity_reached: true }
            else
              raise ArgumentError, "Unexpected passkey enrollment outcome"
            end
          end

          private

          def render_enrollment_refusal(message)
            render ENROLLMENT_TEMPLATE, status: :unprocessable_content,
                                        locals: { step_up_unavailable: true, unavailable_message: message }
          end
        end
      end
    end
  end
end

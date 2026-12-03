# frozen_string_literal: true

module Base
  module App
    module Identity
      module Email
        class EnrollmentsController < CredentialEnrollmentController
          AUTHENTICATION_MODE = :private
          BROWSER_BINDING_KEY = :base_app_email_enrollment_browser_binding

          declare_authentication_mode! :private
          step_up only: %i(new create), scope: "settings_email_add", bootstrap: true, at: :action

          public

          def new
            authorize!(ClientEmail, to: :create?)
            purpose = resolve_enrollment_purpose!(kind: "email")
            return unless purpose

            render :new, locals: { purpose: }
          end

          def create
            authorize!(ClientEmail, to: :create?)
            purpose = resolve_enrollment_purpose!(kind: "email")
            return unless purpose

            reference = RpFirstMethodEnrollment.issue(
              actor: current_client, session: enrollment_session, method: "email", purpose:,
              browser_binding: session[BROWSER_BINDING_KEY] ||= SecureRandom.urlsafe_base64(32),
            )
            return head :forbidden unless reference

            query = { attempt_ref: reference, ri: params[:ri] }
            query[:flow] = "addition" if purpose == "addition"
            origin = ClientRegistrationPeerValue.auth_origin
            location = "#{origin}/verification/registration/email/new?#{query.compact.to_query}"
            respond_with_enrollment_location(location)
          end
        end
      end
    end
  end
end

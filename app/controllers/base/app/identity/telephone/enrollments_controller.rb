# frozen_string_literal: true

module Base
  module App
    module Identity
      module Telephone
        class EnrollmentsController < CredentialEnrollmentController
          AUTHENTICATION_MODE = :private
          BROWSER_BINDING_KEY = :base_app_telephone_enrollment_browser_binding

          declare_authentication_mode! :private
          step_up only: %i(new create), scope: "settings_telephone_add", at: :action

          public

          def new
            authorize!(ClientTelephone, to: :create?)
            purpose = resolve_enrollment_purpose!(kind: "telephone")
            return unless purpose

            render :new, locals: { purpose: }
          end

          def create
            authorize!(ClientTelephone, to: :create?)
            purpose = resolve_enrollment_purpose!(kind: "telephone")
            return unless purpose

            reference = RpFirstMethodEnrollment.issue(
              actor: current_client, session: enrollment_session, method: "telephone", purpose:,
              browser_binding: session[BROWSER_BINDING_KEY] ||= SecureRandom.urlsafe_base64(32),
            )
            return head :forbidden unless reference

            query = { attempt_ref: reference, ri: params[:ri], flow: "addition" }
            origin = ClientRegistrationPeerValue.auth_origin
            location = "#{origin}/verification/registration/telephone/new?#{query.compact.to_query}"
            respond_with_enrollment_location(location)
          end
        end
      end
    end
  end
end

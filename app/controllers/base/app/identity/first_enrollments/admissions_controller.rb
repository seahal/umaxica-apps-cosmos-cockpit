# frozen_string_literal: true

module Base
  module App
    module Identity
      module FirstEnrollments
        class AdmissionsController < BaseController
          AUTHENTICATION_MODE = :private
          declare_authentication_mode! :private
          step_up only: %i(new create), scope: "settings_email_add", bootstrap: true, at: :action

          public

          def new
            return refuse_unavailable_registration unless eligible_for_first_registration?

            render :new
          end

          def create
            return refuse_unavailable_registration unless eligible_for_first_registration?

            kind = params.fetch(:kind)
            reference = RpFirstMethodEnrollment.issue(
              actor: current_client, session: enrollment_session, method: kind,
              browser_binding: session[BROWSER_BINDING_KEY] ||= SecureRandom.urlsafe_base64(32),
            )
            return head :forbidden unless reference

            query = { attempt_ref: reference, ri: params[:ri] }.compact.to_query
            location = "#{ClientRegistrationPeerValue.auth_origin}/verification/registration/#{kind}/new?#{query}"
            return render json: { location: } if request.format.json?

            redirect_to_surface_url(location, status: :see_other)
          end

          private

          def refuse_unavailable_registration
            return if reject_step_up_for_authentication_context! || step_up_session_revoked?
            return head :forbidden if current_client.security_mode_advanced?
            return render plain: t("auth.step_up.recovery_required"),
                          status: :forbidden if available_step_up_methods.empty?

            email = params.fetch(:kind) == "email"
            scope = email ? "settings_email_add" : "settings_totp_add"
            return if require_declared_step_up!(scope:) == false

            path =
              if email
                new_base_app_identity_email_path(ri: params[:ri])
              else
                new_base_app_identity_totp_path(ri: params[:ri])
              end
            redirect_to(path, status: :see_other)
          end
        end
      end
    end
  end
end

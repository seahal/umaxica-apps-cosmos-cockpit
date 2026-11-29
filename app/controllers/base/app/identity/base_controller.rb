# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      class BaseController < Base::App::ApplicationController
        AUTHENTICATION_MODE = :private
        declare_authentication_mode! :private

        private

        def render_credential_unavailable(
          back_path, status: :ok, message: t("base.app.credential_lists.operation_unavailable")
        )
          render inertia: "base/app/identity/credential_form", status:, props: {
            title: t("base.app.credential_lists.operation_title"),
            back_link: { label: t("actions.back"), href: back_path },
            unavailable_message: message,
          }
        end

        def first_method_resource_addition(kind:, back_path:)
          return if reject_step_up_for_authentication_context! || step_up_session_revoked?

          if current_client.security_mode_id == SecurityModeConfigurable::NORMAL &&
              StepUpBootstrapEligibilityQuery.for_app_session?(
                actor: current_client, session: browser_rp_access_state.rp_session,
              )
            return redirect_to(
              new_base_app_identity_first_enrollment_admission_path(kind:, ri: params[:ri]), status: :see_other,
            )
          end

          if available_step_up_methods.empty?
            return render_credential_unavailable(
              back_path, status: :unprocessable_content, message: t("auth.step_up.recovery_required"),
            )
          end
          return if require_declared_step_up! == false

          render_credential_unavailable(back_path)
        end
      end
    end
  end
end

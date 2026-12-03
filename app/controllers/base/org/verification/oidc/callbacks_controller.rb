# frozen_string_literal: true

module Base
  module Org
    module Verification
      module Oidc
        class CallbacksController < Base::Org::ApplicationController
          AUTHENTICATION_MODE = :private
          declare_authentication_mode! :private

          public

          def show
            authorize!(current_operator, to: :show?)
            response.set_header("Cache-Control", "private, no-store")
            response.set_header("Referrer-Policy", "no-referrer")
            return head :conflict if request.head? || !params[:state].is_a?(String)

            target = RpStepUpCallback.call(
              cell: RpCellBinding.for_client(oidc_client_id), rp_session: browser_rp_access_state&.rp_session,
              state: params[:state], issuer: params[:iss], error: params[:error],
              code: params[:code], actor: current_operator,
              browser_nonce: session[BaseAdmissionBrowserBinding::BROWSER_NONCE_SESSION_KEY],
            )
            return render_step_up_login_required(target) if target.is_a?(RpStepUpCallback::LoginRequired)

            return head :conflict unless target

            redirect_to(target, status: :see_other, allow_other_host: false)
          end

          private

          def render_step_up_login_required(target)
            render(
              "shared/identity/step_up_login_required",
              layout: "standalone_ceremony", status: :unauthorized,
              locals: {
                back_path: base_org_identity_path(ri: params[:ri]),
                sign_in_path: rp_sign_path(**{ ri: params[:ri], target_link_uri: target.return_path }.compact),
              },
            )
          end
        end
      end
    end
  end
end

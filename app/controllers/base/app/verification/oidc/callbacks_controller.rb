# frozen_string_literal: true

module Base
  module App
    module Verification
      module Oidc
        class CallbacksController < Base::App::ApplicationController
          AUTHENTICATION_MODE = :private
          declare_authentication_mode! :private

          public

          def show
            authorize!(current_client, to: :show?)
            response.set_header("Cache-Control", "private, no-store")
            response.set_header("Referrer-Policy", "no-referrer")
            return head :conflict if request.head? || !params[:state].is_a?(String)

            target = RpStepUpCallback.call(
              cell: RpCellBinding.for_client(oidc_client_id), rp_session: browser_rp_access_state&.rp_session,
              state: params[:state], issuer: params[:iss], error: params[:error],
              code: params[:code], actor: current_client,
              browser_nonce: session[BaseAdmissionBrowserBinding::BROWSER_NONCE_SESSION_KEY],
            )
            return render_step_up_login_required(target) if target.is_a?(RpStepUpCallback::LoginRequired)

            if target == :signed_out
              reset_session
              clear_browser_rp_cookies!
              Actor.clear
              session[:base_app_session_change] = "signed_out"
              return redirect_to(rp_sign_path(ri: params[:ri]), status: :see_other, allow_other_host: false)
            end

            return install_rotated_session!(target) if target.is_a?(RpStepUpEvidenceInstaller::Rotation)

            return head :conflict unless target

            redirect_to(target, status: :see_other, allow_other_host: false)
          end

          private

          def render_step_up_login_required(target)
            render(
              "shared/identity/step_up_login_required",
              layout: "standalone_ceremony", status: :unauthorized,
              locals: {
                back_path: base_app_identity_path(ri: params[:ri]),
                sign_in_path: rp_sign_path(**{ ri: params[:ri], target_link_uri: target.return_path }.compact),
              },
            )
          end

          def install_rotated_session!(rotation)
            nonce = session[BaseAdmissionBrowserBinding::BROWSER_NONCE_SESSION_KEY]
            intent =
              RpBaseAppRecord.connected_to(role: :writing) do
                evidence = RpBaseAppSessionStepUpEvidence.find_by!(rp_session_id: rotation.session.id)
                RpSecretStepUpIntent.find_by(rp_step_up_state_id: evidence.rp_step_up_state_id)
              end
            reset_session
            if intent
              session[BaseAdmissionBrowserBinding::BROWSER_NONCE_SESSION_KEY] = nonce
              if intent.action == "reserve"
                session[:client_secret_operation] =
                  { "id" => intent.target_ref, "session_ref" => rotation.session.public_id }
              end
            end
            clear_browser_rp_cookies!
            Actor.clear
            session[:base_app_session_change] = "rotated"
            cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] =
              OidcRpBrowserCredentialContract.session_cookie_options(
                expires_at: rotation.session.absolute_expires_at + OidcCallback::SESSION_RENEWAL_COOKIE_GRACE,
              ).merge(value: rotation.session.public_id)
            redirect_to(rotation.return_target, status: :see_other, allow_other_host: false)
          end
        end
      end
    end
  end
end

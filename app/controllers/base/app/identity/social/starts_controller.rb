# frozen_string_literal: true

module Base
  module App
    module Identity
      module Social
        class StartsController < ::Base::App::Identity::BaseController
          include ::SocialLinkBrowserBinding

          AUTHENTICATION_MODE = :private
          declare_authentication_mode! :private
          step_up only: :create, scope: "settings_social_link", at: :action

          before_action :verify_social_link_form, only: :create

          public

          def create
            authorize!(current_client, to: :update?)
            return if reject_step_up_for_authentication_context! || step_up_session_revoked?

            provider = params.expect(:provider)
            return head :not_found unless ClientExternalIdentity::PROVIDERS.include?(provider)

            return head :service_unavailable unless BaseAppSocialLinkAvailabilityPolicy.available?(provider)

            return if require_declared_step_up! == false

            evidence = current_step_up_evidence

            result = RpSocialLinkIssuer.call(
              actor: current_client, session: browser_rp_access_state.rp_session, evidence:, provider:,
              browser_binding: ensure_social_link_browser_binding!,
            )
            case result.status
            when :issued
              query = { flow_id: result.flow_id, flow_version: 0, ri: params[:ri] }.compact.to_query
              response.set_header("Referrer-Policy", "no-referrer")
              redirect_to(
                "#{ClientRegistrationPeerValue.auth_origin}/social/link_start?#{query}",
                status: :see_other, allow_other_host: true,
              )
            when :verification_required
              redirect_to(base_app_identity_social_path(provider, ri: params[:ri]), status: :see_other)
            when :refused
              render plain: t("base.shared.identity.social_identities.link_refused"), status: :unprocessable_content
            else
              raise ArgumentError, "Unexpected social link issue outcome"
            end
          end
        end
      end
    end
  end
end

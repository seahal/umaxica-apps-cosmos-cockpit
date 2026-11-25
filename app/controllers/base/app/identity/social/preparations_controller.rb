# frozen_string_literal: true

module Base
  module App
    module Identity
      module Social
        class PreparationsController < ::Base::App::Identity::BaseController
          include ::SocialLinkBrowserBinding

          AUTHENTICATION_MODE = :private
          declare_authentication_mode! :private
          layout "standalone_ceremony"
          before_action :protect_handoff_response
          rescue_from SocialLinkStartMessageValue::Invalid, SocialLinkHandoffEnvelopeValue::Invalid, with: :refuse
          rescue_from OidcOpJwksClient::FetchError, OpenSSL::PKey::PKeyError, with: :unavailable

          before_action :verify_social_link_form, only: :create

          public

          def show
            authorize!(current_client, to: :update?)
            challenge = params[:link_challenge]
            claims = verify_challenge(challenge)
            attempt = bound_attempt(claims)
            return refuse unless attempt

            render :show, locals: { challenge:, provider: attempt.provider.capitalize }
          end

          def create
            authorize!(current_client, to: :update?)
            claims = verify_challenge(params[:link_challenge])
            attempt = bound_attempt(claims)
            return refuse unless attempt

            reference = RpSocialLinkReferencesValue.attempt_reference(attempt.public_id)
            return refuse unless ActiveSupport::SecurityUtils.secure_compare(
              attempt.attempt_ref_digest, RpSocialLinkReferencesValue.attempt_digest(reference),
            )

            pem = Rails.application.credentials.dig(:social_link, :access_recipient_public_key)
            return unavailable unless pem.is_a?(String) && pem.present?

            handoff = SocialLinkStartMessageValue.issue(
              type: SocialLinkStartMessageValue::HANDOFF_TYPE, issuer: ClientRegistrationPeerValue.base_origin,
              audience: ClientRegistrationPeerValue.auth_origin,
              issuer_id: JitSecurityJwtRegistry.surface("BASE_APP").id,
              attributes: claims.slice("flow_id", "flow_version", "challenge_id", "access_browser_digest")
                .merge("attempt_ref" => reference),
              deadline: [attempt.expires_at, Time.zone.at(claims.fetch("exp"))].min,
            )
            sealed = SocialLinkHandoffEnvelopeValue.seal(handoff, recipient: OpenSSL::PKey.read(pem))
            query = { link_handoff: sealed, ri: params[:ri] }.compact.to_query
            redirect_to(
              "#{ClientRegistrationPeerValue.auth_origin}/social/link_handoff?#{query}",
              status: :see_other, allow_other_host: true,
            )
          end

          private

          def verify_challenge(challenge)
            issuer = ClientRegistrationPeerValue.auth_origin
            key_lookup =
              lambda do |kid|
                lookup = OidcOpJwksClient.for_jwks_uri("#{issuer}/.well-known/jwks.json").lookup(kid)
                raise OidcOpJwksClient::FetchError if lookup.unavailable?

                lookup.key if lookup.found?
              end
            SocialLinkStartMessageValue.verify(
              challenge, type: SocialLinkStartMessageValue::CHALLENGE_TYPE,
                         issuer:, audience: ClientRegistrationPeerValue.base_origin, key_lookup:,
            )
          end

          def bound_attempt(claims)
            browser_binding = social_link_browser_binding
            rp_session = browser_rp_access_state.rp_session
            return unless browser_binding && rp_session.is_a?(RpBaseAppSession)

            RpBaseAppRecord.connected_to(role: :writing) do
              now = RpBaseAppRecord.database_now
              next unless rp_session.reload.active?(now:)

              RpSocialLinkAttempt.where("expires_at > ?", now).find_by(
                public_id: claims.fetch("flow_id"), version: claims.fetch("flow_version"), state: "issued",
                rp_session_id: rp_session.id,
                browser_binding_digest: RpSocialLinkReferencesValue.browser_digest(browser_binding),
              )
            end
          end

          def protect_handoff_response
            response.set_header("Cache-Control", "private, no-store")
            response.set_header("Referrer-Policy", "no-referrer")
          end

          def refuse
            render plain: t("base.shared.identity.social_identities.link_refused"), status: :unprocessable_content
          end

          def unavailable
            head :service_unavailable
          end
        end
      end
    end
  end
end

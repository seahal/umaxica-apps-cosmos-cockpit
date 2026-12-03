# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      module Mfa
        class ChallengesController < BaseController
          include ::SurfaceInertiaPage

          AUTHENTICATION_MODE = :private

          layout "base/app/inertia"
          inertia_share chrome: -> { surface_chrome }
          inertia_share clear_history: -> { session[:inertia_clear_history] == true }

          declare_authentication_mode! :private

          public

          def show
            authorize!(current_client, to: :show?)
            advanced = current_client.security_mode_advanced?
            active_passkey_count = current_client.client_passkeys.active.limit(2).count
            render inertia: true, props: {
              title: t("base.app.identity.mfa_challenge"),
              mode_label: advanced ? t("base.app.identity.mfa_mode_advanced") : t("base.app.identity.mfa_mode_normal"),
              unavailable_message: t("base.app.identity.mfa_mode_change_unavailable"),
              prerequisite: passkey_prerequisite(advanced:, active_passkey_count:),
              sign_out_message: t("base.app.identity.mfa_success_sign_out"),
              verification_link: {
                label: t("actions.continue"),
                href: base_app_verification_path(
                  ri: params[:ri], return_target: base_app_identity_mfa_challenge_path(ri: nil),
                ),
              },
              up_link: {
                label: t("base.shared.identity.up_link"),
                href: base_app_identity_path(ri: params[:ri]),
              },
            }
          end

          private

          def passkey_prerequisite(advanced:, active_passkey_count:)
            return if advanced || active_passkey_count >= 2

            {
              message: t("sign.app.settings.mfa.show.advanced_requires_two_passkeys"),
              link: {
                label: t("base.shared.identity.links.passkey"),
                href: base_app_identity_passkeys_path(ri: params[:ri]),
              },
            }
          end
        end
      end
    end
  end
end

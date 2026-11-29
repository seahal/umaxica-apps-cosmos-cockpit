# typed: false
# frozen_string_literal: true

module Base
  module App
    class IdentitiesController < Base::App::ApplicationController
      include ::SurfaceInertiaPage

      AUTHENTICATION_MODE = :private

      layout "base/app/inertia"
      inertia_share chrome: -> { surface_chrome }
      inertia_share clear_history: -> { session[:inertia_clear_history] == true }

      declare_authentication_mode! :private

      public

      def show
        authorize!(current_client, to: :show?)
        render inertia: true, props: {
          title: "Identity",
          description: "Signed in",
          up_link: dashboard_up_link(label: t("base.shared.identity.up_link")),
          sections: identity_hub_sections,
        }
      end

      private

      def identity_hub_sections
        [
          identity_profile_section,
          identity_security_section,
          identity_sessions_section,
          identity_external_services_section,
          identity_account_section,
        ]
      end

      def identity_profile_section
        {
          heading: t("base.shared.identity.sections.profile"),
          items: [
            identity_hub_link(:emails, base_app_identity_emails_path(ri: params[:ri])),
            identity_hub_link(:telephones, base_app_identity_telephones_path(ri: params[:ri])),
            identity_hub_link(:birthdate, base_app_identity_birthdate_path(ri: params[:ri])),
          ],
        }
      end

      def identity_security_section
        {
          heading: t("base.shared.identity.sections.security"),
          items: [
            identity_hub_link(:passkey, base_app_identity_passkeys_path(ri: params[:ri])),
            identity_hub_link(:totp, base_app_identity_totps_path(ri: params[:ri])),
            identity_hub_link(:secrets, base_app_secrets_path(ri: params[:ri])),
            {
              label: t("base.app.identity.mfa_challenge"),
              href: base_app_identity_mfa_challenge_path(ri: params[:ri]),
            },
            {
              label: t("sign.app.settings.mfa.show.reset_title"),
              href: base_app_identity_mfa_reset_path(ri: params[:ri]),
            },
          ],
        }
      end

      def identity_sessions_section
        {
          heading: t("base.shared.identity.links.sessions"),
          items: [
            {
              label: t("base.app.identity.sessions.inventory"),
              href: base_app_identity_sessions_path(ri: params[:ri]),
            },
          ],
        }
      end

      def identity_external_services_section
        provider_status = BaseAppSocialIdentityPresenter.new(current_client)
        {
          heading: t("base.shared.identity.sections.external_services"),
          providers: %w(google apple).map do |provider|
            href = base_app_identity_social_path(provider, ri: params[:ri])
            provider_status.summary(provider).merge(href:)
          end,
        }
      end

      def identity_account_section
        {
          heading: t("base.shared.identity.sections.account"),
          items: [
            identity_hub_link(:withdrawal, new_base_app_identity_withdrawal_path(ri: params[:ri])),
          ],
        }
      end

      def identity_hub_link(key, href)
        { label: t(key, scope: "base.shared.identity.links"), href: href }
      end
    end
  end
end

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
        region = params[:ri]
        [
          identity_profile_section(region),
          identity_contact_methods_section(region),
          identity_experience_section(region),
          identity_security_section(region),
          identity_sessions_section(region),
          identity_account_section(region),
        ]
      end

      def identity_profile_section(region)
        identity_section(
          t("base.shared.identity.sections.profile"),
          [
            identity_link(t("base.shared.identity.links.birthdate"), base_app_identity_birthdate_path(ri: region)),
          ],
        )
      end

      def identity_contact_methods_section(region)
        provider_status = BaseAppSocialIdentityPresenter.new(current_client)
        {
          heading: t("base.app.identity.contact_methods"),
          lists: [
            {
              items: [
                identity_link(t("base.shared.identity.links.emails"), base_app_identity_emails_path(ri: region)),
                identity_link(
                  t("base.shared.identity.links.telephones"),
                  base_app_identity_telephones_path(ri: region),
                ),
              ],
            },
            {
              heading: t("base.app.identity.social_connections"),
              items: %w(google apple).map do |provider|
                summary = provider_status.summary(provider)
                {
                  label: summary.fetch(:name),
                  description: summary.fetch(:status_label),
                  href: base_app_identity_social_path(provider, ri: region),
                }
              end,
            },
          ],
        }
      end

      def identity_experience_section(region)
        identity_section(
          t("base.shared.identity.sections.experience"),
          [
            identity_link(t("base.shared.identity.links.experience"), base_app_identity_experience_path(ri: region)),
          ],
        )
      end

      def identity_security_section(region)
        identity_section(
          t("base.shared.identity.sections.security"),
          [
            identity_link(t("base.shared.identity.links.passkey"), base_app_identity_passkeys_path(ri: region)),
            identity_link(t("base.shared.identity.links.totp"), base_app_identity_totps_path(ri: region)),
            identity_link(t("base.shared.identity.links.secrets"), base_app_secrets_path(ri: region)),
            identity_link(t("base.app.identity.mfa_challenge"), base_app_identity_mfa_challenge_path(ri: region)),
            identity_link(
              t("sign.app.settings.mfa.show.reset_title"),
              base_app_identity_mfa_reset_path(ri: region),
            ),
          ],
        )
      end

      def identity_sessions_section(region)
        identity_section(
          t("base.shared.identity.links.sessions"),
          [
            identity_link(t("base.app.identity.sessions.inventory"), base_app_identity_sessions_path(ri: region)),
            identity_link(t("base.shared.identity.links.activities"), base_app_identity_activities_path(ri: region)),
          ],
        )
      end

      def identity_account_section(region)
        identity_section(
          t("base.shared.identity.sections.account"),
          [
            identity_link(
              t("base.shared.identity.links.withdrawal"),
              new_base_app_identity_withdrawal_path(ri: region),
            ),
          ],
        )
      end

      def identity_section(heading, items)
        { heading:, lists: [{ items: }] }
      end

      def identity_link(label, href)
        { label:, href: }
      end
    end
  end
end

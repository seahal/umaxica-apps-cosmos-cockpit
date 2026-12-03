# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      class SocialController < BaseController
        include ::SurfaceInertiaPage
        include ::SocialLinkBrowserBinding
        include ::CloudflareTurnstile
        include ::TurnstilePageProps

        AUTHENTICATION_MODE = :private
        declare_authentication_mode! :private
        step_up only: :show, scope: "settings_social_link", at: :action
        step_up only: %i(edit destroy), scope: "settings_social_unlink", at: :action

        layout "base/app/inertia"
        inertia_share chrome: -> { surface_chrome }
        inertia_share clear_history: -> { session[:inertia_clear_history] == true }

        public

        def show
          authorize!(current_client, to: :show?)
          provider = params.expect(:id)
          provider_status = BaseAppSocialIdentityPresenter.new(current_client)
          scope = provider_status.unreleased?(provider) ? "settings_social_unlink" : "settings_social_link"
          return if require_declared_step_up!(scope:) == false

          unlink =
            if provider_status.unreleased?(provider)
              {
                label: t("base.shared.identity.social_identities.unlink"),
                href: edit_base_app_identity_social_path(provider, ri: params[:ri]),
                **unlink_availability,
              }
            end
          render inertia: true, props: {
            provider: provider_status.summary(provider),
            up_link: {
              label: t("base.shared.identity.up_link"),
              href: base_app_identity_path(ri: params[:ri]),
            },
            unlink:,
            link: (link_form(provider) unless unlink),
            link_error: link_error_for(provider),
          }
        end

        def edit
          authorize!(current_client, to: :show?)
          return if require_declared_step_up! == false

          render_unlink_confirmation
        end

        def destroy
          actor = current_client
          authorize!(actor, to: :update?)
          return if reject_step_up_for_authentication_context! || step_up_session_revoked?
          return render_unlink_confirmation(status: :service_unavailable, error: unlink_unavailable_message) unless
            unlink_available?

          provider = params.expect(:id)
          return if require_declared_step_up! == false
          # A failed or missing challenge leaves the binding unchanged (docs/security/turnstile.md).
          unless cloudflare_turnstile_stealth_validation["success"]
            return render_unlink_confirmation(status: :unprocessable_content, error: t("turnstile_error"))
          end

          evidence = current_step_up_evidence

          outcome = BaseAppSocialUnlinkOperation.call(
            actor:, session: browser_rp_access_state.rp_session, evidence:, provider:,
          )
          case outcome
          when :unlinked
            record_social_unlinked(actor, provider)
            redirect_to(provider_path(provider), status: :see_other)
          when :no_binding, :verification_required
            redirect_to(provider_path(provider), status: :see_other)
          when :blocked
            render_unlink_confirmation(
              status: :unprocessable_content, error: t("base.shared.identity.social_identities.unlink_blocked"),
            )
          else
            raise ArgumentError, "Unexpected social unlink outcome"
          end
        end

        private

        # The unlink is already committed; the activity entry is best-effort and falls back to the
        # Chronicle outbox, so its failure never reverses or blocks the unlink.
        def record_social_unlinked(actor, provider)
          AuthenticationAuditWriter.write(
            ClientChronicle, ClientChronicleEvent::SOCIAL_UNLINKED,
            resource: actor, ip_address: request.remote_ip, context: { provider: },
          )
        end

        def link_form(provider)
          available = BaseAppSocialLinkAvailabilityPolicy.available?(provider)
          {
            action: base_app_identity_social_start_path(ri: params[:ri]),
            provider:,
            label: t("base.shared.identity.social_identities.link_submit"),
            available:,
            unavailable_reason: (t("base.shared.identity.social_identities.link_unavailable") unless available),
          }
        end

        def link_error_for(provider)
          binding = social_link_browser_binding
          return unless binding

          rp_session = browser_rp_access_state.rp_session
          return unless rp_session.is_a?(RpBaseAppSession)

          failed =
            RpBaseAppRecord.connected_to(role: :writing) do
              now = RpBaseAppRecord.database_now
              attempt = RpSocialLinkAttempt.where(
                rp_session_id: rp_session.id, provider:,
                browser_binding_digest: RpSocialLinkReferencesValue.browser_digest(binding),
              ).where("expires_at > ?", now - RpSocialLinkAttempt::LIFETIME).order(updated_at: :desc, id: :desc).first
              next false unless attempt && attempt.state != "completed"

              RpSocialLinkAttempt::TERMINAL_REFUSALS.include?(attempt.state) || attempt.expires_at <= now
            end
          return unless failed

          response.set_header("Cache-Control", "private, no-store")
          t("base.shared.identity.social_identities.link_refused")
        end

        def unlink_available? = true

        def unlink_unavailable_message
          t("base.shared.identity.social_identities.unlink_unavailable")
        end

        def unlink_availability
          available = unlink_available?
          { available:, unavailable_reason: (unlink_unavailable_message unless available) }
        end

        def provider_path(provider)
          base_app_identity_social_path(provider, ri: params[:ri])
        end

        def render_unlink_confirmation(status: :ok, error: nil)
          authorize!(current_client, to: :show?)
          provider = params.expect(:id)
          provider_status = BaseAppSocialIdentityPresenter.new(current_client)
          raise ActiveRecord::RecordNotFound unless provider_status.unreleased?(provider)

          name = provider_status.summary(provider).fetch(:name)
          path = provider_path(provider)
          render inertia: "base/app/identity/social/edit", status:, props: {
            title: t("base.shared.identity.social_identities.unlink_title", provider: name),
            description: t("base.shared.identity.social_identities.unlink_confirmation", provider: name),
            up_link: { label: t("actions.back"), href: path },
            form: {
              action: path,
              submit_label: t("base.shared.identity.social_identities.unlink"),
              turnstile: turnstile_stealth_props,
              **unlink_availability,
            },
            error:,
          }
        end
      end
    end
  end
end

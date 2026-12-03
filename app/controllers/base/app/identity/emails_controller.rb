# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      class EmailsController < BaseController
        include ::SurfaceInertiaPage

        AUTHENTICATION_MODE = :private

        layout "base/app/inertia"
        inertia_share chrome: -> { surface_chrome }
        inertia_share clear_history: -> { session[:inertia_clear_history] == true }

        declare_authentication_mode! :private

        before_action :authorize_email_inventory!, only: :index
        step_up only: :index, scope: "settings_email"
        step_up only: %i(show edit update destroy), scope: "settings_email", at: :action
        step_up only: %i(new create), scope: "settings_email_add", bootstrap: true, at: :action

        public

        def index
          emails = current_client.client_emails.order(created_at: :asc)
          render inertia: true, props: emails_index_props(emails)
        end

        def show
          email = current_client.client_emails.find_by!(public_id: params.expect(:id))
          authorize!(email, to: :update?)
          return if require_declared_step_up! == false

          row = serialize_email(email)
          render inertia: "base/app/identity/credential_detail", props: {
            title: t("base.app.credential_lists.email.title"),
            back_link: { label: t("actions.back"), href: base_app_identity_emails_path(ri: params[:ri]) },
            fields: [
              { term: t("activerecord.attributes.user_email.address"), description: row.fetch(:cells).first },
              { term: t("base.app.credential_lists.status"), description: row.fetch(:cells).last },
            ],
            edit_link: { label: t("actions.edit"), href: row.fetch(:href) },
          }
        end

        def new
          authorize!(ClientEmail, to: :create?)
          redirect_to(new_base_app_identity_email_enrollment_path(ri: params[:ri]), status: :see_other)
        end

        def edit
          email = current_client.client_emails.find_by!(public_id: params.expect(:id))
          authorize!(email, to: :edit?)
          return if require_declared_step_up! == false

          render_email_preferences(email)
        end

        def create = new

        def update
          email = current_client.client_emails.find_by!(public_id: params.expect(:id))
          authorize!(email, to: :update?)
          return if require_declared_step_up! == false

          preferences = params.expect(email: %i(promotional notifiable))
          unless preferences.values.all? { |value| [true, false, "1", "0"].include?(value) }
            return render_email_preferences(email, status: :unprocessable_content)
          end

          current_client.with_lock do
            email.lock!
            return head :unauthorized unless current_step_up_evidence

            unless email.subscription_preferences_locked?
              email.update!(preferences)
              if email.saved_change_to_promotional? || email.saved_change_to_notifiable?
                ClientContactAuditOutbox.record_preferences_changed!(actor: current_client, email:)
              end
            end
          end
          redirect_to(base_app_identity_emails_path(ri: params[:ri]), status: :see_other)
        rescue ActiveRecord::RecordInvalid
          render_email_preferences(email, status: :unprocessable_content)
        end

        def destroy
          email = current_client.client_emails.find_by!(public_id: params.expect(:id))
          authorize!(email, to: :destroy?)
          return if require_declared_step_up! == false

          result = BaseAppEmailRemovalCommitter.call(
            actor: current_client, session: browser_rp_access_state.rp_session,
            evidence: current_step_up_evidence, public_id: email.public_id,
          )
          case result
          when :removed
            redirect_to(base_app_identity_emails_path(ri: params[:ri]), status: :see_other)
          when :verification_required
            redirect_to(edit_base_app_identity_email_path(email.public_id, ri: params[:ri]), status: :see_other)
          when :blocked
            render_email_preferences(email, status: :unprocessable_content, removal_blocked: true)
          else
            raise ArgumentError, "Unexpected email removal outcome"
          end
        end

        private

        def authorize_email_inventory! = authorize!(ClientEmail, to: :index?)

        def render_email_preferences(email, status: :ok, removal_blocked: false)
          props = email_preferences_props(email, status:)
          removal = email_removal_props(email, removal_blocked:)
          props[:removal] = removal if removal
          # A refused removal explains itself through the removal block, not the preferences form.
          props[:error_messages] = [] if removal_blocked
          render inertia: "base/app/identity/emails/preferences", status:, props:
        end

        # Retired rows and protected rows offer no removal (specs/base-app-email-removal/spec.md AC-1).
        def email_removal_props(email, removal_blocked:)
          return unless email.binding_effective? && !email.undeletable?

          if !removal_blocked && AuthMethodGuard.can_remove_email?(current_client, email)
            {
              action: base_app_identity_email_path(email.public_id, ri: params[:ri]),
              label: t("actions.delete"),
              confirmation: t("base.shared.identity.email_preferences.remove_confirm"),
            }
          else
            { blocked_reason: t("base.shared.identity.email_preferences.remove_blocked") }
          end
        end

        def email_preferences_props(email, status:)
          {
            title: t("base.shared.identity.email_preferences.title"),
            address: email.address,
            editable: !email.subscription_preferences_locked?,
            locked_message: t("base.shared.identity.email_preferences.locked"),
            up_link: { label: t("actions.back"), href: base_app_identity_emails_path(ri: params[:ri]) },
            form: {
              action: base_app_identity_email_path(email.public_id, ri: params[:ri]),
              notifiable: email.notifiable,
              notifiable_label: t("base.shared.identity.email_preferences.notifiable"),
              promotional: email.promotional,
              promotional_label: t("base.shared.identity.email_preferences.promotional"),
              submit_label: t("actions.save"),
            },
            error_messages: (status == :unprocessable_content) ? [t("errors.messages.invalid_request")] : [],
          }
        end

        def emails_index_props(emails)
          props = {
            title: t("base.app.credential_lists.email.title"),
            description: t("base.app.credential_lists.email.description"),
            back_link: { label: t("base.shared.identity.up_link"), href: base_app_identity_path(ri: params[:ri]) },
            columns: [
              t("activerecord.attributes.user_email.address"),
              t("base.app.credential_lists.status"),
            ],
            empty_message: t("views.sign.app.settings.emails.index.empty"),
            rows: emails.map { |email| serialize_email(email) },
          }

          if contact_addition_offered?
            props[:add_link] = {
              label: t("base.app.credential_lists.email.add"),
              href: new_base_app_identity_email_enrollment_path(ri: params[:ri]),
            }
          else
            props[:add_unavailable_message] = t("base.app.credential_lists.email.add_unavailable")
          end
          props
        end

        def contact_addition_offered?
          return true if current_client.security_mode_id == SecurityModeConfigurable::NORMAL &&
            StepUpBootstrapEligibilityQuery.for_app_session?(
              actor: current_client, session: browser_rp_access_state.rp_session,
            )

          available_step_up_methods.present?
        end

        def serialize_email(email)
          verified = [ClientEmailStatus::VERIFIED, ClientEmailStatus::VERIFIED_WITH_SIGN_UP]
            .include?(email.user_email_status_id)
          status =
            verified ?
                       t("views.sign.app.settings.emails.index.verified") :
                       t("views.sign.app.settings.emails.index.unverified")
          { key: email.public_id,
            href: edit_base_app_identity_email_path(email.public_id, ri: params[:ri]),
            cells: [email.address.to_s, status], }
        end
      end
    end
  end
end

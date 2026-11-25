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

        public

        def index
          authorize!(ClientEmail, to: :index?)
          emails = current_client.client_emails.order(created_at: :asc)
          render inertia: true, props: emails_index_props(emails)
        end

        def edit
          email = current_client.client_emails.find_by!(public_id: params.expect(:id))
          authorize!(email, to: :edit?)
          return if require_step_up!(scope: "settings_email") == false

          render_email_preferences(email)
        end

        def update
          email = current_client.client_emails.find_by!(public_id: params.expect(:id))
          authorize!(email, to: :update?)
          unless current_step_up_evidence
            return redirect_to(edit_base_app_identity_email_path(email.public_id, ri: params[:ri]), status: :see_other)
          end
          return if require_step_up!(scope: "settings_email") == false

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

        private

        def render_email_preferences(email, status: :ok)
          render inertia: "base/app/identity/emails/preferences", status:, props: {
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
          {
            title: "Emails",
            empty_message: t("views.sign.app.settings.emails.index.empty"),
            back_link: {
              label: t("sign.app.settings.show.back"),
              href: base_app_identity_path(ri: params[:ri]),
            },
            table_headings: {
              address: t("activerecord.attributes.user_email.address"),
              status: "Status",
            },
            emails: emails.map { |email| serialize_email(email) },
          }
        end

        def serialize_email(email)
          verified = [ClientEmailStatus::VERIFIED, ClientEmailStatus::VERIFIED_WITH_SIGN_UP]
            .include?(email.user_email_status_id)
          {
            public_id: email.public_id,
            edit_link: {
              label: t("actions.edit"), href: edit_base_app_identity_email_path(email.public_id, ri: params[:ri]),
            },
            address: email.address,
            status_label: verified ?
              t("views.sign.app.settings.emails.index.verified") : t("views.sign.app.settings.emails.index.unverified"),
          }
        end
      end
    end
  end
end

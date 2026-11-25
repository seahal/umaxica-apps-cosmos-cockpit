# typed: false
# frozen_string_literal: true

module Base
  module Org
    module Identity
      class EmailsController < ::Base::Org::ApplicationController
        include ::SurfaceInertiaPage

        AUTHENTICATION_MODE = :private

        layout "base/org/inertia"
        inertia_share chrome: -> { surface_chrome }
        inertia_share clear_history: -> { session[:inertia_clear_history] == true }

        declare_authentication_mode! :private

        public

        def index
          authorize!(OperatorEmail, to: :index?)
          @staff_emails = current_operator.staff_emails.order(created_at: :asc)
          render inertia: true, props: index_page_props
        end

        def edit
          email = current_operator.staff_emails.find_by!(public_id: params.expect(:id))
          authorize!(email, to: :edit?)
          return if require_step_up!(scope: "settings_email") == false

          render_email_preferences(email)
        end

        def update
          email = current_operator.staff_emails.find_by!(public_id: params.expect(:id))
          authorize!(email, to: :update?)
          unless current_step_up_evidence
            return redirect_to(edit_base_org_identity_email_path(email.public_id, ri: params[:ri]), status: :see_other)
          end
          return if require_step_up!(scope: "settings_email") == false

          preferences = params.expect(email: %i(promotional notifiable))
          unless preferences.values.all? { |value| [true, false, "1", "0"].include?(value) }
            return render_email_preferences(email, status: :unprocessable_content)
          end

          current_operator.with_lock do
            email.lock!
            return head :unauthorized unless current_step_up_evidence

            email.update!(preferences)
          end
          redirect_to(base_org_identity_emails_path(ri: params[:ri]), status: :see_other)
        rescue ActiveRecord::RecordInvalid
          render_email_preferences(email, status: :unprocessable_content)
        end

        private

        def render_email_preferences(email, status: :ok)
          render inertia: "base/org/identity/emails/preferences", status:, props: {
            title: t("base.shared.identity.email_preferences.title"),
            address: email.address,
            editable: true,
            locked_message: t("base.shared.identity.email_preferences.locked"),
            up_link: { label: t("actions.back"), href: base_org_identity_emails_path(ri: params[:ri]) },
            form: {
              action: base_org_identity_email_path(email.public_id, ri: params[:ri]),
              notifiable: email.notifiable,
              notifiable_label: t("base.shared.identity.email_preferences.notifiable"),
              promotional: email.promotional,
              promotional_label: t("base.shared.identity.email_preferences.promotional"),
              submit_label: t("actions.save"),
            },
            error_messages: (status == :unprocessable_content) ? [t("errors.messages.invalid_request")] : [],
          }
        end

        def index_page_props
          {
            title: t("controller.sign.app.setting.index.email"),
            back_link: { label: t("sign.org.settings.show.back"), href: base_org_identity_path(ri: params[:ri]) },
            columns: {
              value: t("activerecord.attributes.staff_email.address"),
              status: t("activerecord.attributes.staff_email.status"),
            },
            empty_message: t("sign.org.settings.email.index.empty"),
            entries: @staff_emails.map { |email| serialize_email(email) },
          }
        end

        def serialize_email(email)
          verified = [OperatorEmailStatus::ACTIVE, OperatorEmailStatus::VERIFIED]
            .include?(email.staff_email_status_id)
          {
            public_id: email.public_id,
            edit_link: {
              label: t("actions.edit"), href: edit_base_org_identity_email_path(email.public_id, ri: params[:ri]),
            },
            value: email.address,
            status: page_t("views.sign.org.settings.emails.index.#{verified ? "verified" : "unverified"}"),
          }
        end
      end
    end
  end
end

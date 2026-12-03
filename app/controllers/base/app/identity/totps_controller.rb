# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      class TotpsController < BaseController
        include ::SurfaceInertiaPage

        AUTHENTICATION_MODE = :private

        layout "base/app/inertia"
        inertia_share chrome: -> { surface_chrome }
        inertia_share clear_history: -> { session[:inertia_clear_history] == true }

        declare_authentication_mode! :private

        step_up only: :show, scope: "settings_totp"
        step_up only: %i(edit update destroy), scope: "settings_totp", at: :action
        step_up only: %i(new create), scope: "settings_totp_add", bootstrap: true, at: :action

        public

        def index
          authorize!(ClientTotpCredential, to: :index?)
          @totps = current_client.client_totp_credentials
            .where.not(user_identity_totp_credential_status_id: ClientTotpCredentialStatus::DELETED)
            .order(created_at: :asc)
          render inertia: true, props: index_page_props
        end

        def show
          find_totp
          authorize!(@totp)
          render_totp_details
        end

        # The admission owns both first registration and Step-Up-gated addition
        # (specs/base-app-totp-management/spec.md AC-1).
        def new
          authorize!(ClientTotpCredential, to: :create?)
          return if reject_step_up_for_authentication_context! || step_up_session_revoked?

          redirect_to(
            new_base_app_identity_totp_enrollment_path(ri: params[:ri]), status: :see_other,
          )
        end

        def edit
          find_totp
          authorize!(@totp, to: :edit?)
          return if require_declared_step_up! == false

          render_totp_name
        end

        def create = new

        def update
          find_totp
          authorize!(@totp, to: :update?)
          return if require_declared_step_up! == false

          title = params.expect(credential: [:name]).fetch(:name) { raise ActionController::ParameterMissing, :name }
          return render_totp_name(status: :unprocessable_content) unless title.is_a?(String) && title.length <= 32

          updated =
            current_client.with_lock do
              @totp.lock!
              return head :unauthorized unless current_step_up_evidence

              raise ActiveRecord::RecordNotFound if @totp.deleted?

              @totp.update(title:)
            end
          return render_totp_name(status: :unprocessable_content) unless updated

          redirect_to(base_app_identity_totp_path(@totp.public_id, ri: params[:ri]), status: :see_other)
        end

        def destroy
          find_totp
          authorize!(@totp, to: :destroy?)
          return if require_declared_step_up! == false

          result = BaseAppTotpRemoval.call(
            actor: current_client, session: browser_rp_access_state.rp_session,
            evidence: current_step_up_evidence, public_id: @totp.public_id,
          )
          case result
          when :removed
            redirect_to(base_app_identity_totps_path(ri: params[:ri]), status: :see_other)
          when :verification_required
            redirect_to(base_app_identity_totp_path(@totp.public_id, ri: params[:ri]), status: :see_other)
          when :blocked
            render_totp_details(status: :unprocessable_content)
          else
            raise ArgumentError, "Unexpected TOTP removal outcome"
          end
        end

        private

        def render_totp_details(status: :ok)
          removal =
            if @totp.active? || @totp.inactive?
              if status == :ok && AuthMethodGuard.can_remove_totp?(current_client, @totp)
                {
                  action: base_app_identity_totp_path(@totp.public_id, ri: params[:ri]),
                  label: t("actions.delete"),
                  confirmation: t("base.shared.identity.totps.remove_confirm"),
                }
              else
                { blocked_reason: t("base.shared.identity.totps.remove_blocked") }
              end
            end
          props = show_page_props
          props[:removal] = removal if removal
          render inertia: "base/app/identity/totps/show", status:, props:
        end

        def render_totp_name(status: :ok)
          path = base_app_identity_totp_path(@totp.public_id, ri: params[:ri])
          render inertia: "base/app/identity/totps/edit", status:, props: {
            title: t("base.shared.identity.totps.title"),
            up_link: { label: t("actions.back"), href: path },
            form: {
              action: path,
              label: t("activerecord.attributes.user_totp_credential.title"),
              name: @totp.title,
              required: false,
              maxlength: 32,
              submit_label: t("actions.save"),
            },
            error_messages: (status == :unprocessable_content) ? [t("errors.messages.invalid_request")] : [],
          }
        end

        def step_up_requirement(scope:, **options)
          if scope == "settings_totp" && action_name == "show"
            credential = current_client.client_totp_credentials.find_by!(public_id: params.expect(:id))
            return super(scope: scope, **options.merge(resource_ref: credential.public_id))
          end

          super
        end

        def find_totp
          @totp = current_client.client_totp_credentials
            .where.not(user_identity_totp_credential_status_id: ClientTotpCredentialStatus::DELETED)
            .find_by!(public_id: params.expect(:id))
        end

        def index_page_props
          props = {
            title: t("base.shared.identity.totps.title"),
            description: t("base.shared.identity.totps.description"),
            back_link: { label: t("base.shared.identity.up_link"), href: base_app_identity_path(ri: params[:ri]) },
            columns: [
              t("activerecord.attributes.user_totp_credential.title"),
              t("activerecord.attributes.user_totp_credential.last_otp_at"),
              t("base.shared.identity.totps.status_label"),
            ],
            empty_message: t("messages.no_totp_found"),
            rows: @totps.map { |totp| serialize_totp(totp) },
          }

          if totp_addition_offered?
            props[:add_link] = {
              label: t("base.app.credential_lists.totp.add"),
              href: new_base_app_identity_totp_enrollment_path(ri: params[:ri]),
            }
          else
            props[:add_unavailable_message] = totp_addition_unavailable_message
          end
          props
        end

        # The list shows the add entry for a first method, or for Normal mode when a Step-Up method
        # and a lifecycle-ADR slot are both available. The enrollment entrance requires Step-Up.
        def totp_addition_offered?
          return false unless current_client.security_mode_id == SecurityModeConfigurable::NORMAL
          return true if StepUpBootstrapEligibilityQuery.for_app_session?(
            actor: current_client, session: browser_rp_access_state.rp_session,
          )

          available_step_up_methods.present? &&
            ClientTotpCredential.slot_consuming.where(user_id: current_client.id).count <
              ClientTotpCredential::MAX_TOTP_SLOTS
        end

        def totp_addition_unavailable_message
          at_slot_limit = ClientTotpCredential.slot_consuming.where(user_id: current_client.id).count >=
            ClientTotpCredential::MAX_TOTP_SLOTS
          if current_client.security_mode_id != SecurityModeConfigurable::NORMAL || at_slot_limit
            return t("base.app.credential_lists.totp.add_unavailable")
          end

          unavailable_step_up_message(current_client)
        end

        def serialize_totp(totp)
          {
            key: totp.public_id,
            href: base_app_identity_totp_path(totp.public_id, ri: params[:ri]),
            cells: [totp.title.presence || "-", formatted_last_otp_at(totp), totp_status_label(totp)],
          }
        end

        def show_page_props
          {
            title: t("base.shared.identity.totps.show_title"),
            description: t("base.shared.identity.totps.show_description"),
            back_link: { label: t("actions.back"), href: base_app_identity_totps_path(ri: params[:ri]) },
            edit_link: {
              label: t("actions.edit"),
              href: edit_base_app_identity_totp_path(@totp.public_id, ri: params[:ri]),
            },
            totp: {
              public_id: @totp.public_id,
              title: @totp.title,
              last_otp_at: formatted_last_otp_at(@totp),
              status: totp_status_label(@totp),
            },
          }
        end

        def totp_status_label(totp)
          case totp.user_identity_totp_credential_status_id
          when ClientTotpCredentialStatus::ACTIVE then t("base.shared.identity.totps.statuses.active")
          when ClientTotpCredentialStatus::INACTIVE then t("base.shared.identity.totps.statuses.inactive")
          when ClientTotpCredentialStatus::REVOKED then t("base.shared.identity.totps.statuses.revoked")
          when ClientTotpCredentialStatus::DELETED then t("base.shared.identity.totps.statuses.deleted")
          when ClientTotpCredentialStatus::NOTHING then t("base.shared.identity.totps.statuses.nothing")
          else raise ArgumentError, "unsupported TOTP credential status"
          end
        end

        def formatted_last_otp_at(totp)
          value = totp.last_otp_at
          usable = (value.is_a?(Time) || value.is_a?(ActiveSupport::TimeWithZone)) && value > Time.zone.at(0)
          usable ? l(value, format: :short) : "-"
        end
      end
    end
  end
end

# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      class SessionsController < BaseController
        include ::SurfaceInertiaPage

        AUTHENTICATION_MODE = :private

        declare_authentication_mode! :private

        step_up only: %i(destroy destroy_one), scope: "session_revoke_all", at: :action

        public

        def index
          authorize!(current_client, to: :show?)
          response.headers["Vary"] = "Accept, X-Inertia"

          respond_to do |format|
            format.html { render inertia: true, props: inventory_page_props }
            format.json do
              if request.headers.key?("X-Inertia") || request.headers["Accept"] != "application/json"
                head :not_acceptable
              else
                render json: session_inventory
              end
            end
          end
        end

        def destroy
          authorize!(current_client, to: :update?)
          revoke_sessions
        end

        def destroy_one
          authorize!(current_client, to: :update?)
          revoke_sessions(target_ref: params.expect(:id))
        end

        private

        def inventory_page_props
          {
            title: t("base.shared.identity.sessions.title"),
            description: t("base.app.identity.rp_sessions_description"),
            inventory_url: base_app_identity_sessions_path(ri: params[:ri]),
            loading_message: t("base.shared.identity.sessions.loading"),
            unavailable_message: t("base.shared.identity.sessions.unavailable"),
            empty_message: t("base.shared.identity.sessions.empty"),
            current_label: t("base.shared.identity.sessions.current_session"),
            created_label: t("base.shared.identity.sessions.columns.created"),
            expires_label: t("base.shared.identity.sessions.columns.expires_at"),
            sign_out_label: t("base.app.identity.log_out_session"),
            sign_out_all_label: t("base.app.identity.log_out_other_sessions"),
            sign_out_confirmation: t("base.app.identity.sessions.index.revoke_confirm"),
            sign_out_all_confirmation: t("base.app.identity.sessions.index.revoke_others_confirm"),
            cancel_label: t("actions.cancel"),
            up_link: {
              label: t("base.shared.identity.up_link"),
              href: base_app_sessions_path(ri: params[:ri]),
            },
          }
        end

        # Action URLs contain signed target references and must never enter Inertia history.
        def session_inventory
          current_session = browser_rp_access_state.rp_session
          rows =
            active_sessions_for(current_session).map do |record|
              current = record.id == current_session.id
              {
                current:,
                created: l(record.created_at, format: :short),
                expires: l(record.absolute_expires_at, format: :short),
                sign_out_url: current ? nil : session_sign_out_url(record),
              }
            end
          sign_out_all_url = base_app_other_sessions_path(ri: params[:ri]) if rows.any? { |row| !row[:current] }
          { sessions: rows, sign_out_all_url: }
        end

        def active_sessions_for(current_session)
          RpBaseAppRecord.connected_to(role: :writing) do
            binding = RpBaseAppOpSessionBinding.find(current_session.op_session_binding_id)
            RpBaseAppSession.active_for_identity(binding.identity_binding_id, now: RpBaseAppRecord.database_now)
              .order(created_at: :desc, id: :desc)
              .select(:id, :created_at, :absolute_expires_at).to_a
          end
        end

        def session_sign_out_url(record)
          ref = record.signed_id(purpose: RpBaseAppSession::SIGN_OUT_REFERENCE_PURPOSE)
          sign_out_base_app_session_path(ref, ri: params[:ri])
        end

        def revoke_sessions(target_ref: nil)
          return if require_declared_step_up! == false

          BaseAppOtherSessionsRevoker.call(
            actor: current_client, current_session: browser_rp_access_state.rp_session,
            evidence: current_step_up_evidence, target_ref:,
          )
          redirect_to(base_app_identity_sessions_path(ri: params[:ri]), status: :see_other)
        rescue BaseAppOtherSessionsRevoker::Denied
          head :forbidden
        rescue ActiveRecord::RecordNotFound
          head :not_found
        end

        def step_up_navigation_targets
          location = base_app_identity_sessions_path(ri: nil)
          { return_target: location, cancel_target: location }
        end
      end
    end
  end
end

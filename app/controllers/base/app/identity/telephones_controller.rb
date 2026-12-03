# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      class TelephonesController < BaseController
        include ::SurfaceInertiaPage

        AUTHENTICATION_MODE = :private

        layout "base/app/inertia"
        inertia_share chrome: -> { surface_chrome }
        inertia_share clear_history: -> { session[:inertia_clear_history] == true }

        declare_authentication_mode! :private

        before_action :authorize_telephone_inventory!, only: :index
        step_up only: :index, scope: "settings_telephone"
        step_up only: %i(show edit update destroy), scope: "settings_telephone", at: :action
        step_up only: %i(new create), scope: "settings_telephone_add", at: :action

        public

        def index
          telephones = current_client.client_telephones.order(created_at: :asc)
          render inertia: true, props: telephones_index_props(telephones)
        end

        def show
          telephone = owned_telephone
          authorize!(telephone, to: :update?)
          return if require_declared_step_up! == false

          number, status = serialize_telephone(telephone).fetch(:cells)
          render inertia: "base/app/identity/credential_detail", props: {
            title: t("base.app.credential_lists.telephone.title"),
            back_link: { label: t("actions.back"), href: base_app_identity_telephones_path(ri: params[:ri]) },
            fields: [
              { term: t("activerecord.attributes.user_telephone.number"), description: number },
              { term: t("base.app.credential_lists.status"), description: status },
            ],
          }
        end

        def new
          authorize!(ClientTelephone, to: :create?)
          redirect_to(new_base_app_identity_telephone_enrollment_path(ri: params[:ri]), status: :see_other)
        end

        def edit
          authorize!(owned_telephone, to: :update?)
          unavailable_telephone_operation
        end

        def create = new

        def update = edit

        def destroy
          authorize!(owned_telephone, to: :destroy?)
          unavailable_telephone_operation
        end

        private

        def owned_telephone = current_client.client_telephones.find_by!(public_id: params.expect(:id))

        def unavailable_telephone_operation
          return if require_declared_step_up! == false

          render_credential_unavailable(base_app_identity_telephones_path(ri: params[:ri]))
        end

        def authorize_telephone_inventory! = authorize!(ClientTelephone, to: :index?)

        def telephones_index_props(telephones)
          {
            title: t("base.app.credential_lists.telephone.title"),
            description: t("base.app.credential_lists.telephone.description"),
            back_link: { label: t("base.shared.identity.up_link"), href: base_app_identity_path(ri: params[:ri]) },
            columns: [
              t("activerecord.attributes.user_telephone.number"),
              t("base.app.credential_lists.status"),
            ],
            empty_message: t("views.sign.app.settings.telephones.index.empty"),
            rows: telephones.map { |telephone| serialize_telephone(telephone) },
          }.tap do |props|
            if contact_addition_offered?
              props[:add_link] = {
                label: t("base.app.credential_lists.telephone.add"),
                href: new_base_app_identity_telephone_enrollment_path(ri: params[:ri]),
              }
            else
              props[:add_unavailable_message] = t("base.app.credential_lists.telephone.add_unavailable")
            end
          end
        end

        def contact_addition_offered?
          available_step_up_methods.present?
        end

        def serialize_telephone(telephone)
          verified = [ClientTelephoneStatus::VERIFIED, ClientTelephoneStatus::VERIFIED_WITH_SIGN_UP]
            .include?(telephone.user_telephone_status_id)
          status =
            verified ?
                       t("views.sign.app.settings.telephones.index.verified") :
                       t("views.sign.app.settings.telephones.index.unverified")
          {
            key: telephone.public_id,
            href: base_app_identity_telephone_path(telephone.public_id, ri: params[:ri]),
            cells: [telephone.number.to_s, status],
          }
        end
      end
    end
  end
end

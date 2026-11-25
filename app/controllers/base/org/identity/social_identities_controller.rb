# typed: false
# frozen_string_literal: true

module Base
  module Org
    module Identity
      class SocialIdentitiesController < ::Base::Org::ApplicationController
        include ::SurfaceInertiaPage

        AUTHENTICATION_MODE = :private
        declare_authentication_mode! :private

        layout "base/org/inertia"
        inertia_share chrome: -> { surface_chrome }
        inertia_share clear_history: -> { session[:inertia_clear_history] == true }

        public

        def index
          authorize!(current_operator, to: :show?)
          linked = OperatorEntraIdentity.exists?(
            operator_id: current_operator.id, status_id: OperatorEntraIdentityState::ACTIVE,
          )
          render inertia: true, props: {
            title: t("base.shared.identity.social_identities.title"),
            up_link: {
              label: t("base.shared.identity.up_link"),
              href: base_org_identity_path(ri: params[:ri]),
            },
            providers: [
              {
                name: "Microsoft Entra ID",
                status_label: linked ?
                  t("base.shared.identity.social_identities.linked") :
                  t("base.shared.identity.social_identities.unlinked"),
              },
            ],
          }
        end
      end
    end
  end
end

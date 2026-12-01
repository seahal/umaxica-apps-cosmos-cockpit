# typed: false
# frozen_string_literal: true

module Base
  module App
    module Identity
      module Mfa
        class ResetsController < BaseController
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
              title: t("sign.app.settings.mfa.show.reset_title"),
              description: t("sign.app.settings.mfa.show.reset_unavailable"),
              up_link: {
                label: t("base.shared.identity.up_link"),
                href: base_app_identity_path(ri: params[:ri]),
              },
            }
          end
        end
      end
    end
  end
end

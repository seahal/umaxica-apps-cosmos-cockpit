# typed: false
# frozen_string_literal: true

module Base
  module Org
    module Api
      module V0
        module Identity
          # OP-root selection for non-Base RP cells. The Base Org Self-RP reads its own RP-session
          # selection in BrowserRpAuthentication and does not call this endpoint.
          class SelectionsController < ActionController::API
            include ::DefaultNoStore

            prepend_before_action :apply_default_no_store
            include ::AvatarAuthorityApiEndpoint

            ensure_fqdn_gate_first!
            prepend_before_action :apply_default_no_store
            rate_limit(
              to: 120,
              within: 1.minute,
              by: -> { request.remote_ip },
              name: "owner_api_ip",
              store: rate_limit_store,
              with: -> { render_rate_limited(retry_after: 60) },
            )
            AUTHENTICATION_MODE = :open
            AVATAR_SURFACE = "org"

            before_action :authenticate_avatar_caller!

            public

            def show
              render json: {
                persona_public_id: avatar_root.try(:selected_account_public_id),
                collective_public_id: avatar_root.try(:selected_collective_public_id),
                collective_unit_public_id: avatar_root.try(:selected_collective_unit_public_id),
                avatar_public_id: avatar_root.try(:selected_avatar_public_id),
                selected_at: avatar_root.try(:selected_at)&.iso8601(6),
              }
            end
          end
        end
      end
    end
  end
end

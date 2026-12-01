# typed: false
# frozen_string_literal: true

# Anonymous Base com surface.
#
# The com realm has no principal, credential, session, or admission boundary: it renders the
# public preference entry and operational endpoints for anyone who reaches the corporate host.
# This controller therefore owns only the anonymous request lifecycle:
#
#   host/rate/no-store -> CSRF/Origin -> anonymous actor context -> preference transport ->
#   localization/theme -> action
#
# It deliberately does not include ActorSupport, BrowserRpAuthentication, or
# the withdrawal/verification/session-limit/authorization callbacks: each of those reads or
# resolves a principal, and a com request must never read another surface's credential, session,
# or actor. The anonymous context is installed explicitly and cleared when the request ends, so
# localization, theme, and URL overlay keep working without leaving actor state on the thread.
module Base
  module Com
    class ApplicationController < ActionController::Base
      include ::FqdnAvailabilityGate
      include ::RateLimit
      include ::DefaultNoStore

      include ::Session
      include ::PreferenceGlobal
      include ::ComAnonymousActorContext

      include ::SignErrorResponses
      include ::Finisher
      include ::BaseExperienceContext
      include ::SurfaceChrome

      AUTHENTICATION_MODE = :deny_all

      prepend_before_action :enforce_fqdn_availability!

      layout "base/com/inertia"
      inertia_share chrome: -> { surface_chrome }

      allow_browser versions: :modern

      rescue_from ApplicationError, with: :handle_application_error
      rescue_from ActionController::InvalidCrossOriginRequest, with: :handle_csrf_failure

      rate_limit(
        to: 300,
        within: 1.minute,
        by: -> { request.remote_ip },
        scope: "base_com_default_web",
        name: "default_web",
        store: rate_limit_store,
        with: -> { render_rate_limited(retry_after: 60) },
      )
      before_action :set_anonymous_context
      before_action :reset_flash
      before_action :resolve_param_context
      before_action :set_region
      before_action :hydrate_anonymous_preferences
      before_action :apply_localization_preferences
      before_action :set_locale
      before_action :set_timezone
      before_action :set_color_theme
      after_action :refresh_base_display_snapshot
      before_action :set_current_observability
      prepend_around_action :with_anonymous_context_lifecycle

      # Rails validates Origin and Fetch Metadata first; require its session-bound token before
      # surface callbacks. This is the only write protection the anonymous surface has, so it
      # stays ahead of every action.
      prepend_before_action :require_authenticity_token_for_unsafe_request!
      protect_from_forgery using: :header_or_legacy_token, with: :exception, prepend: true
      ensure_fqdn_gate_first!
      prepend_before_action :apply_default_no_store

      private

      def experience_realm = :com

      def chrome_banner(_domain) = nil

      def require_authenticity_token_for_unsafe_request!
        return unless protect_against_forgery?
        return if request.get? || request.head? || verified_query_request?
        return if any_authenticity_token_valid?

        instrument_unverified_request
        handle_unverified_request
      end
    end
  end
end

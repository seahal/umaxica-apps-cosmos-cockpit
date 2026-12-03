# typed: false
# frozen_string_literal: true

# Blocks protected requests by an actor in a restricted withdrawal state.
# Closing operators can still use the Org withdrawal information page.
#
# Shared by retained Base and Tech request controllers so the withdrawal rule and allowlist remain
# explicit at the request boundary.
module AuthenticationWithdrawalGate
  extend ActiveSupport::Concern

  private

  def enforce_withdrawal_gate!
    return unless logged_in?
    return unless current_resource
    return unless withdrawal_restricted_resource?(current_resource)

    # Allowlist: withdrawal flow
    return if withdrawal_gate_allowlisted?

    # API/JSON: return 403 Forbidden
    if request.format.json? || !request.format.html?
      render json: { error: "WITHDRAWAL_REQUIRED" }, status: :forbidden
      return
    end

    case withdrawal_gate_surface_family
    when "app"
      head :forbidden
    when "org"
      redirect_to(
        base_org_identity_withdrawal_path(ri: params[AuthIoKeys::Params::RI]),
        allow_other_host: false, status: :found,
      )
    else
      raise ArgumentError, "no withdrawal gate configured for controller_path=#{controller_path}"
    end
  end

  def withdrawal_gate_allowlisted?
    return true if controller_path == "rails/health"

    controller_path == "base/org/identity/withdrawals" && action_name == "show"
  end

  def withdrawal_restricted_resource?(resource)
    return true if resource.respond_to?(:closing?) && resource.closing?
    return true if resource.respond_to?(:suspended?) && resource.suspended?
    return true if resource.respond_to?(:terminated?) && resource.terminated?

    resource.respond_to?(:deactivated?) && resource.deactivated?
  end

  # Derives the app/org family from a retained controller path. Unknown families raise instead of
  # crossing request ownership by guessing a destination.
  def withdrawal_gate_surface_family
    controller_path.split("/")[1]
  end
end

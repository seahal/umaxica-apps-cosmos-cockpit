# frozen_string_literal: true

module Exit
  class ApplicationController < ::ApplicationController
    include ::FqdnAvailabilityGate

    layout "standalone_ceremony"

    protect_from_forgery using: :header_or_legacy_token, with: :exception, prepend: true
    ensure_fqdn_gate_first!
    before_action :require_exit_authenticity_token!

    content_security_policy do |policy|
      policy.form_action(:self)
      policy.frame_ancestors(:none)
      policy.worker_src(:none)
    end

    rescue_from ActionController::InvalidCrossOriginRequest, with: :reject_exit_request

    private

    def require_exit_authenticity_token!
      return unless protect_against_forgery?
      return if request.get? || request.head?
      return if any_authenticity_token_valid? && (request.origin.nil? || request.origin == request.base_url)

      instrument_unverified_request
      handle_unverified_request
    end

    def reject_exit_request
      head :unprocessable_content
    end
  end
end

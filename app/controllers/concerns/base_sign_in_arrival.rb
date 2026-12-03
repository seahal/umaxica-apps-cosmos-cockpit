# typed: false
# frozen_string_literal: true

module BaseSignInArrival
  extend ActiveSupport::Concern

  public

  def show
    response.set_header("Cache-Control", "private, no-store")
    response.set_header("Referrer-Policy", "no-referrer")
    resource = current_resource
    authorize!(resource, to: :show?)
    rp_session = browser_rp_access_state.rp_session
    return head(:not_found) unless rp_session

    completion = committed_arrival_for(resource.public_id, rp_session.id)
    return head(:not_found) unless completion

    target = RpTargetLinkUri.normalize(completion.login_attempt.return_path) || rp_default_landing_path
    redirect_to(target, allow_other_host: false, status: :see_other)
  end

  private

  def committed_arrival_for(subject_ref, rp_session_id)
    model = BaseSignInCompletionWriter.model_for(sign_in_arrival_realm)
    model.connection_class_for_self.connected_to(role: :writing) do
      model.joins(:receipt).preload(:login_attempt)
        .where(state: "completed", subject_ref:)
        .find_by(base_sign_in_completion_receipts: { rp_session_id: })
    end
  end
end

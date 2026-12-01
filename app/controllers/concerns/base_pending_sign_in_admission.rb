# typed: false
# frozen_string_literal: true

module BasePendingSignInAdmission
  extend ActiveSupport::Concern
  include BasePendingSignIn

  private

  def set_region
    require_pending_sign_in unless pending_sign_in_read?
    super unless performed?
  end

  def pending_sign_in_read? = request.get? || request.head?

  def require_pending_sign_in
    protect_pending_sign_in_response
    return render_pending_sign_in_unavailable(:conflict) if logged_in? && !performed?
    return if performed?

    reference = cookies[BasePendingSignIn::COOKIE]
    unless reference.is_a?(String) && BasePendingSignIn::REFERENCE.match?(reference)
      return render_pending_sign_in_unavailable(:unauthorized)
    end

    model = BaseSignInCompletionWriter.model_for(pending_sign_in_realm)
    @pending_completion =
      model.connection_class_for_self.connected_to(role: :writing) do
        record = model.preload(:login_attempt, :staging, :receipt)
          .find_by(browser_reference_digest: Digest::SHA256.digest(reference))
        if record && %w(review selection activating).include?(record.state) &&
            record.deadline_at > model.database_now && record.login_attempt.status == "exchanging" &&
            original_pending_browser?(record.login_attempt)
          record
        end
      end
    unless @pending_completion
      clear_pending_sign_in_cookie
      return render_pending_sign_in_unavailable(:unauthorized)
    end

    @pending_actor = pending_account(@pending_completion.subject_ref)
    return if @pending_actor&.sign_in_allowed? && !@pending_actor.withdrawal_in_progress?

    clear_pending_sign_in_cookie
    render_pending_sign_in_unavailable(:forbidden)
  end

  def original_pending_browser?(attempt)
    handle = BaseFapiSlotCookieValue.read(request.headers["Cookie"])
    digest = attempt.class.handle_digest!(handle)
    ActiveSupport::SecurityUtils.secure_compare(digest, attempt.handle_digest)
  rescue BaseFapiSlotCookieValue::Invalid, RpLoginAttemptPersistence::InvalidHandle
    false
  end

  def pending_revision
    raw = params[:revision]
    return raw if raw.is_a?(Integer) && raw >= 0
    return Integer(raw, 10) if raw.is_a?(String) && raw.match?(/\A[0-9]{1,12}\z/)

    raise ActionController::BadRequest
  end

  def render_pending_sign_in_unavailable(status)
    render plain: t("base.sign_in_completion.unavailable"), status: status
  end

  def render_pending_sign_in(**props)
    render inertia: "base/#{pending_sign_in_realm}/sign/in/pending", props: props.merge(
      revision: @pending_completion.revision,
      submitting_label: t("base.sign_in_completion.submitting"),
      cancel: { action: pending_sign_in_path(:completion), label: t("base.sign_in_completion.cancel") },
    ), clear_history: true
  end

  def pending_sign_in_sender
    attempt = @pending_completion.login_attempt
    BaseFapiVisaClient::Sender.new(version: attempt.sender_key_version, thumbprint: attempt.dpop_jkt)
  end
end

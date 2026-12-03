# typed: false
# frozen_string_literal: true

module BasePendingSignInCompletionActions
  extend ActiveSupport::Concern
  include BasePendingSignInSelectionActions
  include OidcRpSessionCookie
  include DisplaySnapshotCookie

  CONFIRMABLE_STATES = %w(selection activating).freeze

  public

  def create
    return render_pending_sign_in_unavailable(:conflict) unless CONFIRMABLE_STATES.include?(@pending_completion.state)

    selection = @pending_completion.staging.selection
    unless selection.present? && pending_selection_options.include?(selection)
      return render plain: t("base.sign_in_completion.invalid_selection"), status: :unprocessable_content
    end

    finalized = activate_and_finalize(pending_revision)
    return render_pending_sign_in_unavailable(:conflict) unless finalized

    finish_pending_sign_in(finalized)
  rescue BaseSignInCompletionWriter::InvalidTransition
    render_pending_sign_in_unavailable(:conflict)
  rescue BaseFapiVisaClient::ExchangeFailed, OidcOpJwksClient::FetchError
    render_pending_sign_in_unavailable(:service_unavailable)
  end

  def destroy
    revision = pending_revision
    return render_pending_sign_in_unavailable(:conflict) unless @pending_completion.revision == revision

    reservation = @pending_completion.reservation_public_id
    decision = pending_sign_in_visa.cancel_reservation(reservation:, revision: 0, sender: pending_sign_in_sender)
    unless decision["reservation"] == reservation && decision["outcome"] == "cancelled"
      return render_pending_sign_in_unavailable(:conflict)
    end

    converge_pending_cancellation
    redirect_to(rp_sign_path(ri: params[:ri]), status: :see_other)
  rescue BaseSignInCompletionWriter::InvalidTransition
    render_pending_sign_in_unavailable(:conflict)
  rescue BaseFapiVisaClient::ExchangeFailed
    render_pending_sign_in_unavailable(:service_unavailable)
  end

  private

  def activate_and_finalize(revision)
    attempt = @pending_completion.login_attempt
    sender = pending_sign_in_sender
    completion = pending_sign_in_writer.begin_activation!(completion: @pending_completion, revision:)
    exchange = BaseSignInActivationOperation.new(
      origin: rp_op_origin, realm: pending_sign_in_realm, visa: pending_sign_in_visa,
    ).call(completion:, attempt:, sender:)
    if exchange == :cancelled
      converge_pending_cancellation
      return
    end
    return unless exchange

    handle = BaseFapiSlotCookieValue.read(request.headers["Cookie"])
    BaseFapiLoginFinalizer.new(origin: rp_op_origin, realm: pending_sign_in_realm).call(
      exchange:, handle:, session_public_id: cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE],
      completion:, revision: completion.revision,
    )
  end

  def converge_pending_cancellation
    pending_sign_in_writer.cancel!(completion: @pending_completion, visa_cancelled: true)
    clear_pending_sign_in_cookie
  end

  def finish_pending_sign_in(finalized)
    request.session_options[:skip] = false
    install_authenticated_session!(finalized.session)
    clear_pending_sign_in_cookie
    apply_completed_experience(finalized)

    delivery_url = committed_delivery_url(finalized.completion)
    if delivery_url && request.headers["X-Inertia"]
      inertia_location(delivery_url)
    elsif delivery_url
      redirect_to(delivery_url, allow_other_host: true, status: :see_other)
    else
      redirect_to(finalized.return_path, allow_other_host: false, status: :see_other)
    end
  end

  def apply_completed_experience(finalized)
    realm = pending_sign_in_realm
    BaseSignInExperienceCommitter.call(
      realm:, actor: @pending_actor, review_values: finalized.review_values,
      browser_reference: cookies["__Host-experience"], host: request.host.downcase, completion: finalized.completion,
    )
    model = (realm == :app) ? AppAccountExperience : OrgAccountExperience
    values =
      model.connection_class_for_self.connected_to(role: :writing) do
        model.find_by(actor_id: @pending_actor.id)&.explicit_values
      end
    if values.present?
      write_display_snapshot!(realm:, values:)
    else
      clear_display_snapshot!(realm:)
    end
  rescue ActiveRecord::ActiveRecordError, ArgumentError, KeyError => e
    clear_display_snapshot!(realm:)
    Rails.logger.warn(JitLogEvent.format("oidc.base_fapi.experience_application_failed", error: e.class.name))
  end

  def committed_delivery_url(completion)
    BaseSignInDispositionOperation.call(realm: pending_sign_in_realm, completion:).delivery_url
  rescue BaseFapiVisaClient::Unavailable, BaseFapiVisaClient::DeadlineExceeded,
         Oidc::AcmeServiceOrigin::ConfigurationUnavailable => e
    Rails.logger.warn(JitLogEvent.format("oidc.base_fapi.disposition_unavailable", error: e.class.name))
    enqueue_disposition_retry(completion)
    nil
  rescue BaseFapiVisaClient::ExchangeFailed => e
    Rails.logger.warn(JitLogEvent.format("oidc.base_fapi.disposition_refused", error: e.class.name))
    nil
  end

  def enqueue_disposition_retry(completion)
    BaseSignInCompletionDispositionJob.perform_later(realm: pending_sign_in_realm, completion_id: completion.id)
  rescue ActiveJob::EnqueueError, SolidQueue::Job::EnqueueError => e
    Rails.logger.warn(JitLogEvent.format("oidc.base_fapi.disposition_enqueue_failed", error: e.class.name))
  end
end

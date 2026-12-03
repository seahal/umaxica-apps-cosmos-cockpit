# typed: false
# frozen_string_literal: true

module BaseFapiCallback
  extend ActiveSupport::Concern

  include OidcCallback
  include OidcSsoInitiator
  include BasePendingSignIn
  include DisplaySnapshotCookie

  WITHDRAWAL_FROZEN_MESSAGE = "凍結されたアカウントです"

  public

  def show
    response.set_header("Cache-Control", "no-store")
    response.set_header("Referrer-Policy", "no-referrer")
    request.session_options[:skip] = true
    return interrupt unless unique_protocol_parameters?

    handle = BaseFapiSlotCookieValue.read(request.headers["Cookie"])
    active = logged_in? ? current_browser_session_security_context&.rp_session : nil
    result = BaseFapiLoginExchangeOperation.new(
      origin: rp_op_origin, redirect_uri: oidc_callback_url, realm: rp_realm.to_sym,
    ).call(
      handle:, state: params[:state], issuer: params[:iss], code: params[:code], error: params[:error],
      active_session_id: active&.id,
    )
    case result.outcome
    when :verified
      complete_ordinary_exchange(result, handle:, session_public_id: active&.public_id)
    when :pending
      admit_pending_exchange(result)
    when :already_completed
      redirect_to(rp_default_landing_path, status: :see_other)
    when :processing
      render plain: "ログイン処理中です", status: :ok
    else
      interrupt
    end
  rescue BaseFapiSlotCookieValue::Invalid, BaseSignInCompletionWriter::InvalidTransition,
         ArgumentError, ActiveRecord::ActiveRecordError
    interrupt
  end

  private

  def complete_ordinary_exchange(result, handle:, session_public_id:)
    finalized = BaseFapiLoginFinalizer.new(origin: rp_op_origin, realm: pending_sign_in_realm).call(
      exchange: result, handle:, session_public_id:,
    )
    if finalized == :withdrawal_frozen
      render plain: WITHDRAWAL_FROZEN_MESSAGE, status: :forbidden
      return
    end
    return interrupt unless finalized

    request.session_options[:skip] = false
    install_authenticated_session!(finalized.session)
    clear_display_snapshot!(realm: rp_realm)
    redirect_to(finalized.return_path, allow_other_host: false, status: :see_other)
  end

  def admit_pending_exchange(result)
    reservation = result.reservation
    subject = reservation.fetch("subject")
    actor = pending_account(subject)
    model = RpLoginAttemptPersistence.model_for(pending_sign_in_realm)
    attempt = model.superclass.connected_to(role: :writing) { model.find(result.attempt_id) }
    frozen = actor&.withdrawal_in_progress?
    if frozen || !actor&.sign_in_allowed?
      cancel_rejected_pending_exchange(reservation.fetch("reservation"), attempt)
      return render plain: WITHDRAWAL_FROZEN_MESSAGE, status: :forbidden if frozen

      return interrupt
    end

    deadline = [attempt.expires_at, Time.iso8601(reservation.fetch("deadline_at"))].min
    offered_review = pending_review_values(actor)
    review_required = offered_review.present?
    reference = SecureRandom.urlsafe_base64(32, false)
    pending_sign_in_writer.create!(
      attempt:, reservation_public_id: reservation.fetch("reservation"), subject_ref: subject,
      browser_reference_digest: Digest::SHA256.digest(reference), deadline_at: deadline,
      review_required:, offered_review:,
    )
    cookies[BasePendingSignIn::COOKIE] =
      BasePendingSignIn::ATTRIBUTES.merge(value: reference, expires: deadline)
    redirect_to(pending_sign_in_path(review_required ? :review : :selection), status: :see_other)
  end

  def cancel_rejected_pending_exchange(reservation, attempt)
    sender = BaseFapiVisaClient::Sender.new(version: attempt.sender_key_version, thumbprint: attempt.dpop_jkt)
    decision = pending_sign_in_visa.cancel_reservation(reservation:, revision: 0, sender:)
    return if decision["reservation"] == reservation && decision["outcome"] == "cancelled"

    Rails.logger.warn(JitLogEvent.format("oidc.base_fapi.pending_rejection_cancellation_unconfirmed"))
  rescue BaseFapiVisaClient::ExchangeFailed, BaseFapiVisaClient::DeadlineExceeded,
         Oidc::AcmeServiceOrigin::ConfigurationUnavailable => e
    Rails.logger.warn(JitLogEvent.format("oidc.base_fapi.pending_rejection_cancellation_failed", error: e.class.name))
  end

  def unique_protocol_parameters?
    names = URI.decode_www_form(request.query_string).map(&:first)
    return false if names.intersect?(%w(id_token access_token refresh_token))

    %w(state iss code error).none? { |name| names.count(name) > 1 }
  end

  def interrupt
    redirect_to(rp_interruption_path(target_link_uri: interrupted_return_target), status: :see_other)
  end

  # The D-151 target the failed attempt was started with, so the interruption page can offer the
  # way back. The stored value is normalized again; the default landing page carries a query and is
  # therefore dropped. Any lookup failure only loses the link, never the interruption itself.
  def interrupted_return_target
    handle = BaseFapiSlotCookieValue.read(request.headers["Cookie"])
    return nil unless handle

    model = RpLoginAttemptPersistence.model_for(rp_realm.to_sym)
    digest = model.handle_digest!(handle)
    stored =
      model.superclass.connected_to(role: :writing) do
        model.where(handle_digest: digest, client_id: model::CLIENT_ID).order(created_at: :desc).pick(:return_path)
      end
    RpTargetLinkUri.normalize(stored)
  rescue BaseFapiSlotCookieValue::Invalid, RpLoginAttemptPersistence::InvalidHandle, ActiveRecord::ActiveRecordError
    nil
  end
end

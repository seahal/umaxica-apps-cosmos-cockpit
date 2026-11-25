# typed: false
# frozen_string_literal: true

module BaseFapiCallback
  extend ActiveSupport::Concern

  include OidcCallback
  include OidcSsoInitiator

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
      complete_exchange(result, handle:, session_public_id: active&.public_id)
    when :already_completed
      redirect_to(rp_default_landing_path, status: :see_other)
    when :processing
      render plain: "ログイン処理中です", status: :ok
    else
      interrupt
    end
  rescue BaseFapiSlotCookieValue::Invalid, ArgumentError, ActiveRecord::ActiveRecordError
    interrupt
  end

  private

  def complete_exchange(result, handle:, session_public_id:)
    finalized = BaseFapiLoginFinalizer.new(origin: rp_op_origin, realm: rp_realm.to_sym).call(
      exchange: result, handle:, session_public_id:,
    )
    # This fixed response is shared with the verified frozen-account sign-in contract.
    if finalized == :withdrawal_frozen
      render plain: "凍結されたアカウントです", status: :forbidden
      return
    end
    return interrupt unless finalized

    request.session_options[:skip] = false
    install_authenticated_session!(finalized.session)
    redirect_to(finalized.return_path, allow_other_host: false, status: :see_other)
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

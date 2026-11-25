# typed: false
# frozen_string_literal: true

module BaseFapiSignEntry
  extend ActiveSupport::Concern

  include OidcRpSignEntry

  public

  def show
    response.set_header("Cache-Control", "no-store")
    return respond_to_live_session if rp_realm == "app" && logged_in?

    handle = BaseFapiSlotCookieValue.read(request.headers["Cookie"])
    if handle
      model = RpLoginAttemptPersistence.model_for(rp_realm.to_sym)
      digest = model.handle_digest!(handle)
      @pending_attempt =
        model.superclass.connected_to(role: :writing) do
          model.active.where(handle_digest: digest, client_id: model::CLIENT_ID)
            .where("expires_at > clock_timestamp()").first
        end
    end
    response.set_header("Referrer-Policy", "same-origin")
    render template: "shared/oidc_rp_sign_entries/show", layout: "standalone_ceremony"
  rescue BaseFapiSlotCookieValue::Invalid, ActiveRecord::ActiveRecordError
    redirect_to(rp_interruption_path(target_link_uri: neutral_sign_target_link_uri), status: :see_other)
  end

  def create
    response.set_header("Cache-Control", "no-store")
    return respond_to_live_session if logged_in?

    result = start_login_attempt
    if result.outcome == :accepted
      cookies[BaseFapiSlotCookieValue::NAME] = {
        value: result.handle, secure: true, httponly: true, same_site: :lax, path: "/", expires: 1.hour.from_now,
      }
      redirect_to(result.location, allow_other_host: true, status: :see_other)
    elsif result.outcome == :unavailable
      request.session_options[:skip] = true
      render plain: t("oidc_rp.retry_later"), status: :service_unavailable
    elsif result.outcome == :conflict
      request.session_options[:skip] = true
      redirect_to(rp_sign_path, status: :see_other)
    else
      request.session_options[:skip] = true
      redirect_to(rp_interruption_path(target_link_uri: neutral_sign_target_link_uri), status: :see_other)
    end
  rescue BaseFapiSlotCookieValue::Invalid
    request.session_options[:skip] = true
    redirect_to(rp_interruption_path(target_link_uri: neutral_sign_target_link_uri), status: :see_other)
  end

  private

  def start_login_attempt
    handle = BaseFapiSlotCookieValue.read(request.headers["Cookie"])
    BaseFapiLoginStartOperation.new(
      origin: rp_op_origin, redirect_uri: oidc_callback_url,
      return_path: RpTargetLinkUri.normalize(params[:target_link_uri]) || rp_default_landing_path,
      prompt: nil, realm: rp_realm.to_sym,
    ).call(handle:, restart_id: params[:restart_id].presence)
  end

  def respond_to_live_session
    return redirect_to(rp_default_landing_path, status: :see_other) unless rp_realm == "app"

    request.session_options[:skip] = true
    reject_authenticated_rp_start!
  end
end

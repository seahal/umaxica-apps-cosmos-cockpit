# frozen_string_literal: true

class Base::App::SecretPresentationsController < Base::App::ApplicationController
  include BaseAppSecretManagement

  AUTHENTICATION_MODE = :private
  declare_authentication_mode! :private
  step_up only: :create, scope: BaseAppSecretManagement::SCOPE, at: :action

  public

  def create
    authorize!(ClientSecretCredential, to: :create?)
    @issuance = ClientSecretIssuance.find_by!(
      public_id: params.expect(:secret_issuance_id), client_id: current_client.id, sign_up_flow_ref: nil,
    )
    return head :service_unavailable unless @issuance.origin == "manual"
    unless secret_rp_session.continues_secret_issuance?(
      issuance_ref: @issuance.public_id, browser_session_ref: @issuance.browser_session_ref,
    )
      raise ActiveRecord::RecordNotFound
    end

    return unless require_secret_operation!(
      "present", @issuance.public_id,
      return_target: base_app_secret_issuance_path(@issuance.public_id),
    )
    return if require_declared_step_up! == false

    @values = ClientSecretPresentationIssuer.call!(
      actor_context: secret_actor_context, token: secret_rp_session, issuance: @issuance,
      step_up_evidence: current_step_up_evidence, browser_nonce: secret_browser_nonce,
    )
    response.headers["Cache-Control"] = "private, no-store"
    response.headers["Referrer-Policy"] = "strict-origin"
    render "base/app/secret_presentations/create", layout: false, locals: {
      confirmation_url: base_app_secret_issuance_path(@issuance.public_id),
      cancel_url: base_app_secret_issuance_path(@issuance.public_id),
      checkpoint_version: nil,
    }
  rescue ClientSecretPresentationIssuer::AlreadyPresented
    session[:inertia_clear_history] = true
    redirect_to(base_app_secret_issuance_path(@issuance.public_id), status: :see_other)
  rescue ClientSecretPresentationIssuer::PayloadUnavailable
    render plain: t("base.app.secrets.payload_unavailable"), status: :gone
  rescue ClientSecretPresentationIssuer::Denied
    render plain: t("errors.messages.invalid_request"), status: :forbidden
  end
end

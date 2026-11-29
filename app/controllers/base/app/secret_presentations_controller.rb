# frozen_string_literal: true

class Base::App::SecretPresentationsController < Base::App::ApplicationController
  AUTHENTICATION_MODE = :private
  declare_authentication_mode! :private
  step_up only: :create, scope: "settings_secret_credential", at: :action

  public

  def create
    authorize!(ClientSecretCredential, to: :create?)
    @issuance = ClientSecretIssuance.find_by!(
      public_id: params.expect(:secret_issuance_id), client_id: current_client.id, sign_up_flow_ref: nil,
    )
    unless current_session_token.continues_secret_issuance?(
      issuance_ref: @issuance.public_id, browser_session_ref: @issuance.browser_session_ref,
    )
      raise ActiveRecord::RecordNotFound
    end

    return if require_declared_step_up!(
      scope: (@issuance.origin == "manual") ? "settings_secret_credential" : "settings_passkey",
    ) == false

    context = ActorValuesContext.empty.with(subject: current_client, actor_type: :client, tld: :app, surface: :base)
    ClientSecretPresentationIssuer.prepare!(
      actor_context: context, token: current_session_token, issuance: @issuance,
      step_up_evidence: current_step_up_evidence,
    )
    @values = ClientSecretPresentationIssuer.call!(
      actor_context: context,
      token: current_session_token, issuance: @issuance, step_up_evidence: current_step_up_evidence,
    )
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
    ClientSecretManualIssuanceInvalidator.call_for_payload_failure!(
      actor_context: context,
      token: current_session_token, issuance: @issuance, purge_after: ClientSecretLifetimesValue.purge_delay,
      step_up_evidence: current_step_up_evidence,
    )
    render plain: t("base.app.secrets.payload_unavailable"), status: :gone
  rescue ClientSecretPresentationIssuer::Denied
    render plain: t("errors.messages.invalid_request"), status: :forbidden
  end

  private

  def step_up_requirement(scope:, **options)
    return super(scope: scope, **options.merge(resource_ref: @issuance.public_id)) if @issuance

    super
  end
end

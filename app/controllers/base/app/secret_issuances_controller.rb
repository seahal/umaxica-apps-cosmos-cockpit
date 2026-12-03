# frozen_string_literal: true

class Base::App::SecretIssuancesController < Base::App::ApplicationController
  include SurfaceInertiaPage
  include BaseAppSecretManagement

  AUTHENTICATION_MODE = :private

  layout "base/app/inertia"
  inertia_share chrome: -> { surface_chrome }
  inertia_share clear_history: -> { session[:inertia_clear_history] == true }

  declare_authentication_mode! :private
  step_up only: :show, scope: "settings_secret_view", at: :action
  step_up only: %i(update destroy reattempt), scope: BaseAppSecretManagement::SCOPE, at: :action
  before_action :load_issuance
  before_action :require_manual_issuance
  rescue_from ClientSecretManagementCommitOperation::AlreadyCommitted,
              ClientSecretStorageConfirmationCommitter::Denied,
              ClientSecretManualIssuanceInvalidator::Denied, with: :deny_secret_operation
  rescue_from ClientSecretStorageConfirmationCommitter::DependencyFailure,
              ClientSecretStorageConfirmationCommitter::TransactionConflict, with: :secret_storage_unavailable
  rescue_from ClientSecretManualReservationIssuer::CapacityFull,
              ClientSecretIssuanceCountValue::ReservationConflict, with: :conflicting_secret_operation

  public

  def show
    authorize!(ClientSecretCredential, to: :create?)
    return if require_declared_step_up! == false

    render inertia: "base/app/secret_issuances/show", props: {
      title: t("base.app.secrets.title"),
      state: @issuance.state(at: Client.database_now).to_s,
      presentation: base_app_secret_issuance_presentation_path(@issuance.public_id),
      confirmation: base_app_secret_issuance_path(@issuance.public_id),
      authenticity_token: form_authenticity_token,
      present_label: t("base.app.secrets.present"),
      confirm_label: t("base.app.secrets.confirm"),
      cancel_label: t("actions.cancel"),
      notice: nil,
      continue_href: base_app_secrets_path(ri: current_region_identifier),
      continue_label: t("actions.continue"),
    }
  end

  def update
    authorize!(ClientSecretCredential, to: :create?)
    return deny_secret_operation unless params[:stored] == "1"

    return unless require_secret_operation!(
      "confirm", @issuance.public_id,
      return_target: base_app_secret_issuance_path(@issuance.public_id),
    )
    return if require_declared_step_up! == false

    ClientSecretStorageConfirmationCommitter.call!(
      actor_context: secret_actor_context, token: secret_rp_session, issuance: @issuance,
      step_up_evidence: current_step_up_evidence, browser_nonce: secret_browser_nonce,
    )
    session[:inertia_clear_history] = true
    redirect_to(base_app_secrets_path, status: :see_other)
  end

  def destroy
    authorize!(ClientSecretCredential, to: :create?)
    return unless require_secret_operation!(
      "cancel", @issuance.public_id,
      return_target: base_app_secret_issuance_path(@issuance.public_id),
    )
    return if require_declared_step_up! == false

    ClientSecretManualIssuanceInvalidator.call!(
      actor_context: secret_actor_context, token: secret_rp_session, issuance: @issuance,
      purge_after: ClientSecretLifetimesValue.purge_delay,
      step_up_evidence: current_step_up_evidence, browser_nonce: secret_browser_nonce,
    )
    session[:inertia_clear_history] = true
    redirect_to(base_app_secrets_path, status: :see_other)
  end

  def reattempt
    authorize!(ClientSecretCredential, to: :create?)
    return if require_declared_step_up! == false

    head :service_unavailable
  end

  private

  def load_issuance
    @issuance = ClientSecretIssuance.find_by!(
      public_id: params.expect(:id), client_id: current_client.id, sign_up_flow_ref: nil,
    )
    unless secret_rp_session.continues_secret_issuance?(
      issuance_ref: @issuance.public_id, browser_session_ref: @issuance.browser_session_ref,
    )
      raise ActiveRecord::RecordNotFound
    end
  end

  def require_manual_issuance
    head :service_unavailable unless @issuance.origin == "manual"
  end

  def secret_storage_unavailable
    head :service_unavailable
  end

  def deny_secret_operation
    render plain: t("errors.messages.invalid_request"), status: :forbidden
  end

  def conflicting_secret_operation
    render plain: t("base.app.secrets.capacity_conflict"), status: :conflict
  end
end

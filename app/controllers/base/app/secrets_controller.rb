# frozen_string_literal: true

class Base::App::SecretsController < Base::App::ApplicationController
  include SurfaceInertiaPage
  include BaseAppSecretManagement

  AUTHENTICATION_MODE = :private

  layout "base/app/inertia"
  inertia_share chrome: -> { surface_chrome }
  inertia_share clear_history: -> { session[:inertia_clear_history] == true }

  declare_authentication_mode! :private

  before_action :authorize_secret_inventory!, only: :index
  step_up only: %i(index show new edit), scope: "settings_secret_view", at: :action
  step_up only: %i(create update destroy), scope: BaseAppSecretManagement::SCOPE, at: :action
  before_action :load_secret, only: %i(show edit update destroy)
  rate_limit to: 5, within: 1.minute, by: -> { current_client.id },
             scope: "base_app_secret", name: "issuance", store: rate_limit_store,
             only: :create, with: -> { render_rate_limited(retry_after: 60) }

  rescue_from ClientSecretManualReservationIssuer::Denied, ClientSecretNameCommitter::Denied,
              ClientSecretRevocationCommitter::Denied, ClientSecretPresentationIssuer::Denied,
              with: :deny_secret_operation
  rescue_from ClientSecretManualReservationIssuer::CapacityFull,
              ClientSecretIssuanceCountValue::ReservationConflict, with: :conflicting_secret_operation
  rescue_from ClientSecretManagementCommitOperation::AlreadyCommitted, with: :conflicting_secret_operation
  rescue_from ClientSecretNameCommitter::InvalidName, with: :invalid_secret_name
  rescue_from ClientSecretNameCommitter::DependencyFailure, ClientSecretNameCommitter::TransactionConflict,
              ClientSecretRevocationCommitter::DependencyFailure, with: :secret_storage_unavailable

  public

  def index
    return if require_declared_step_up! == false

    render inertia: "base/app/secrets/index", props: {
      title: t("base.app.credential_lists.secret.title"),
      description: t("base.app.credential_lists.secret.description"),
      back_link: { label: t("base.shared.identity.up_link"), href: base_app_identity_path(ri: params[:ri]) },
      add_link: { label: t("base.app.secrets.add"), href: new_base_app_secret_path(ri: params[:ri]) },
      columns: [t("base.app.credential_lists.secret.name")],
      rows: current_client.client_secret_credentials.order(:created_at, :id).map { |secret|
        {
          key: secret.public_id,
          href: base_app_secret_path(secret.public_id, ri: params[:ri]),
          cells: [secret.name.to_s],
        }
      },
      empty_message: t("base.app.credential_lists.secret.empty"),
    }
  end

  def show
    authorize!(@secret, to: :show?)
    return if require_declared_step_up! == false

    render_secret_detail
  end

  def new
    authorize!(ClientSecretCredential, to: :create?)
    return if require_declared_step_up! == false

    operation = prepare_manual_operation_locator!
    render inertia: "base/app/secrets/new", props: {
      title: t("base.app.secrets.add"),
      action: base_app_secrets_path,
      authenticity_token: form_authenticity_token,
      submit: t("actions.continue"),
      operation_id: operation.fetch("id"),
    }
  end

  def edit
    authorize!(@secret, to: :update?)
    return if require_declared_step_up! == false

    render_secret_detail
  end

  def create
    authorize!(ClientSecretCredential, to: :create?)
    operation_id = exact_manual_operation_id
    return unless require_secret_operation!("reserve", operation_id, return_target: new_base_app_secret_path)
    return if require_declared_step_up! == false

    issuance = ClientSecretManualReservationIssuer.call!(
      actor_context: secret_actor_context, token: browser_rp_access_state.rp_session, operation_id: operation_id,
      expires_after: ClientSecretLifetimesValue.issuance_ttl,
      browser_nonce: session[BaseAdmissionBrowserBinding::BROWSER_NONCE_SESSION_KEY],
      step_up_evidence: current_step_up_evidence,
    )
    redirect_to(base_app_secret_issuance_path(issuance.public_id), status: :see_other)
  end

  def update
    authorize!(@secret, to: :update?)
    return unless require_secret_operation!(
      "rename", @secret.public_id,
      return_target: edit_base_app_secret_path(@secret.public_id),
    )
    return if require_declared_step_up! == false

    ClientSecretNameCommitter.call!(
      actor_context: secret_actor_context, token: browser_rp_access_state.rp_session, credential: @secret,
      name: params.slice(:name).permit(:name)[:name],
      browser_nonce: session[BaseAdmissionBrowserBinding::BROWSER_NONCE_SESSION_KEY],
      step_up_evidence: current_step_up_evidence,
    )
    redirect_to(base_app_secret_path(@secret.public_id), status: :see_other)
  end

  def destroy
    authorize!(@secret, to: :destroy?)
    return unless require_secret_operation!(
      "revoke", @secret.public_id,
      return_target: edit_base_app_secret_path(@secret.public_id),
    )
    return if require_declared_step_up! == false

    ClientSecretRevocationCommitter.call!(
      actor_context: secret_actor_context, token: browser_rp_access_state.rp_session, credential: @secret,
      purge_after: ClientSecretLifetimesValue.purge_delay,
      browser_nonce: session[BaseAdmissionBrowserBinding::BROWSER_NONCE_SESSION_KEY],
      step_up_evidence: current_step_up_evidence,
    )
    session[:inertia_clear_history] = true
    redirect_to(base_app_secrets_path, status: :see_other)
  end

  private

  def authorize_secret_inventory! = authorize!(ClientSecretCredential, to: :index?)

  def load_secret
    @secret = current_client.client_secret_credentials.find_by!(public_id: params.expect(:id))
  end

  def prepare_manual_operation_locator!
    token_ref = secret_rp_session.public_id.to_s
    locator = session[:client_secret_operation]
    locator = locator.stringify_keys if locator.is_a?(Hash)
    valid_locator = locator.is_a?(Hash) && locator["id"].is_a?(String) &&
      locator["id"].match?(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/) &&
      locator["session_ref"].to_s == token_ref

    if valid_locator
      prior = ClientSecretIssuance.find_by(origin_operation_id: locator["id"], client_id: current_client.id)
      valid_locator = false if prior && %i(confirmed canceled expired).include?(prior.state(at: Client.database_now))
    end

    locator = { "id" => SecureRandom.uuid, "session_ref" => token_ref } unless valid_locator
    session[:client_secret_operation] = locator
    locator
  end

  def exact_manual_operation_id
    operation_id = params[:operation_id]
    locator = session[:client_secret_operation]
    locator = locator.stringify_keys if locator.is_a?(Hash)
    valid_id = operation_id.is_a?(String) &&
      operation_id.match?(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/)
    valid_locator = locator.is_a?(Hash) && locator["id"] == operation_id &&
      locator["session_ref"] == secret_rp_session.public_id
    unless valid_id && valid_locator
      raise ClientSecretManualReservationIssuer::Denied, "Secret operation locator is unavailable"
    end

    operation_id
  end

  def render_secret_detail
    render inertia: "base/app/secrets/show", props: {
      title: t("base.app.secrets.title"),
      name: @secret.name,
      id: @secret.public_id,
      action: base_app_secret_path(@secret.public_id),
      authenticity_token: form_authenticity_token,
      rename: t("base.app.secrets.rename"),
      revoke: t("base.app.secrets.revoke"),
    }
  end

  def deny_secret_operation
    render plain: t("errors.messages.invalid_request"), status: :forbidden
  end

  def conflicting_secret_operation
    render plain: t("base.app.secrets.capacity_conflict"), status: :conflict
  end

  def secret_storage_unavailable
    head :service_unavailable
  end

  def invalid_secret_name
    render plain: t("errors.messages.invalid_request"), status: :unprocessable_content
  end
end

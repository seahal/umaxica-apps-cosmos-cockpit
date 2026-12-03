# frozen_string_literal: true

class Base::App::Identity::PasskeysController < Base::App::Identity::BaseController
  include ::SurfaceInertiaPage
  include ::BaseIdentityPasskeyManagement

  AUTHENTICATION_MODE = :private

  layout "base/app/inertia"
  inertia_share chrome: -> { surface_chrome }
  inertia_share clear_history: -> { session[:inertia_clear_history] == true }

  declare_authentication_mode! :private
  step_up only: %i(show edit update destroy), scope: "settings_passkey", at: :action
  step_up only: %i(new create), scope: "settings_passkey_add", bootstrap: true, at: :action

  public

  def show
    @passkey = current_client.client_passkeys.active.find_by!(public_id: params.expect(:id))
    authorize!(@passkey, to: :show?, with: ClientPasskeyPolicy)
    return if require_declared_step_up! == false

    render_passkey_details
  end

  def new
    authorize!(ClientPasskey, to: :new?)
    return if reject_step_up_for_authentication_context! || step_up_session_revoked?

    if available_step_up_methods.empty?
      unless passkey_bootstrap_eligible?
        return render_credential_unavailable(
          base_app_identity_passkeys_path(ri: params[:ri]), status: :unprocessable_content,
                                                            message: unavailable_step_up_message(current_client),
        )
      end
    elsif require_declared_step_up! == false
      return
    end

    redirect_to(new_base_app_identity_passkey_enrollment_path(ri: params[:ri]), status: :see_other)
  end

  def create = new

  def destroy
    actor = current_client
    @passkey = actor.client_passkeys.active.find_by!(public_id: params.expect(:id))
    authorize!(@passkey, to: :destroy?, with: ClientPasskeyPolicy, context: { user: actor })

    return if require_declared_step_up! == false

    evidence = passkey_step_up_evidence(actor)

    result = BaseAppPasskeyRemoval.call(
      actor:, session: browser_rp_access_state.rp_session, evidence:,
      public_id: @passkey.public_id,
    )
    case result
    when :removed
      redirect_to(passkeys_path, status: :see_other)
    when :verification_required
      redirect_to(passkey_path(@passkey.public_id), status: :see_other)
    when :blocked
      render_passkey_details(status: :unprocessable_content)
    else
      raise ArgumentError, "Unexpected passkey removal outcome"
    end
  end

  private

  def require_passkey_management_step_up! = require_declared_step_up!

  def passkey_bootstrap_eligible?
    StepUpBootstrapEligibilityQuery.for_app_session?(actor: current_client, session: browser_rp_access_state.rp_session)
  end

  def step_up_navigation_targets
    return super if request.get? || request.head?

    location = base_app_identity_passkeys_path(ri: nil)
    { return_target: location, cancel_target: location }
  end

  def passkey_index_props
    props = super
    rows =
      props.delete(:passkeys).map do |passkey|
        { key: passkey.fetch(:public_id),
          href: passkey.fetch(:show_href),
          cells: [passkey.fetch(:description).to_s], }
      end
    action =
      if available_step_up_methods.present? || passkey_bootstrap_eligible?
        {
          add_link: {
            label: t("base.shared.identity.passkeys.enrollment_title"),
            href: new_base_app_identity_passkey_enrollment_path(ri: params[:ri]),
          },
        }
      else
        { add_unavailable_message: unavailable_step_up_message(current_client) }
      end
    props.merge(
      columns: [t("activerecord.attributes.user_passkey.description")],
      rows:,
      **action,
    )
  end

  def render_passkey_details(status: :ok)
    app_session = browser_rp_access_state.rp_session
    removal =
      if status == :ok && AuthMethodGuard.can_remove_passkey?(current_client, @passkey, app_session:)
        {
          action: passkey_path(@passkey.public_id),
          label: t("actions.delete"),
          confirmation: t("base.shared.identity.passkeys.remove_confirmation"),
        }
      else
        { blocked_reason: t("base.shared.identity.passkeys.remove_blocked") }
      end
    render inertia: passkey_show_component, status:, props: passkey_show_props.merge(removal:)
  end

  def edit_passkey_path(passkey)
    edit_base_app_identity_passkey_path(passkey_reference(passkey), ri: params[:ri])
  end

  def passkey_name_too_long?(name) = name.length > 32

  def registration_surface = "app"

  def identity_actor = current_client

  def passkey_class = ClientPasskey
end

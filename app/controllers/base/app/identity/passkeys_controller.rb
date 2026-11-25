# frozen_string_literal: true

class Base::App::Identity::PasskeysController < Base::App::Identity::BaseController
  include ::SurfaceInertiaPage
  include ::BaseIdentityPasskeyManagement

  AUTHENTICATION_MODE = :private

  layout "base/app/inertia"
  inertia_share chrome: -> { surface_chrome }
  inertia_share clear_history: -> { session[:inertia_clear_history] == true }

  declare_authentication_mode! :private

  public

  def show
    @passkey = current_client.client_passkeys.active.find_by!(public_id: params.expect(:id))
    authorize!(@passkey, to: :show?, with: ClientPasskeyPolicy)
    return if require_step_up!(scope: "settings_passkey") == false

    render_passkey_details
  end

  def destroy
    actor = current_client
    @passkey = actor.client_passkeys.active.find_by!(public_id: params.expect(:id))
    authorize!(@passkey, to: :destroy?, with: ClientPasskeyPolicy, context: { user: actor })

    evidence = passkey_step_up_evidence(actor)
    return redirect_to(passkey_path(@passkey.public_id), status: :see_other) unless evidence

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

  def passkey_index_props
    super.merge(
      add_link: {
        label: t("base.shared.identity.passkeys.enrollment_title"),
        href: new_base_app_identity_passkey_enrollment_path(ri: params[:ri]),
      },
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

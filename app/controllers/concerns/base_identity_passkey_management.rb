# frozen_string_literal: true

# Passkey inventory for the Base account screens.
module BaseIdentityPasskeyManagement
  extend ActiveSupport::Concern

  public

  def index
    authorize!(passkey_class, to: :index?)
    @passkeys = passkey_relation.order(created_at: :asc)
    render inertia: passkey_index_component, props: passkey_index_props
  end

  def show
    @passkey = passkey_relation.find_by!(passkey_reference_attribute => params.expect(:id))
    authorize!(@passkey)
    render inertia: passkey_show_component, props: passkey_show_props
  end

  def edit
    passkey = passkey_relation.find_by!(passkey_reference_attribute => params.expect(:id))
    authorize!(passkey, to: :edit?)
    return if require_passkey_management_step_up! == false

    render_passkey_name(passkey)
  end

  def update
    actor = identity_actor
    relation = passkey_relation(actor)
    passkey = relation.find_by!(passkey_reference_attribute => params.expect(:id))
    authorize!(passkey, to: :update?, context: { user: actor })
    return if actor.is_a?(Client) && require_passkey_management_step_up! == false

    evidence = passkey_step_up_evidence(actor)
    unless evidence
      return redirect_to(edit_passkey_path(passkey), status: :see_other)
    end
    return if !actor.is_a?(Client) && require_step_up!(scope: "settings_passkey") == false

    description = params.expect(credential: [:name]).fetch(:name) { raise ActionController::ParameterMissing, :name }
    return render_passkey_name(passkey, status: :unprocessable_content) unless description.is_a?(String)

    description = description.strip
    return render_passkey_name(passkey, status: :unprocessable_content) if passkey_name_too_long?(description)

    updated =
      actor.with_lock do
        passkey.lock!
        next :unauthorized unless passkey_rename_evidence_current?(actor, evidence)

        raise ActiveRecord::RecordNotFound unless relation.exists?(id: passkey.id)

        next false unless passkey.update(description:)

        if passkey.saved_change_to_description?
          PasskeyAuditOutbox.record_for!(
            passkey:, event_type: "passkey.description_changed", surface: registration_surface,
            actor_ref: actor.public_id,
          )
        end
        true
      end
    return head :unauthorized if updated == :unauthorized
    return render_passkey_name(passkey, status: :unprocessable_content) unless updated

    redirect_to(passkey_path(passkey_reference(passkey)), status: :see_other)
  end

  private

  def require_passkey_management_step_up! = require_step_up!(scope: "settings_passkey")

  def passkey_index_props
    {
      title: t("base.shared.identity.passkeys.title"),
      description: t("base.shared.identity.passkeys.description"),
      back_link: { label: t("base.shared.identity.up_link"), href: identity_path },
      empty_message: t("views.sign.app.settings.passkeys.index.empty"),
      passkeys: @passkeys.map { |passkey| serialize_passkey(passkey) },
    }
  end

  def passkey_name_too_long?(_name) = false

  def render_passkey_name(passkey, status: :ok)
    path = passkey_path(passkey_reference(passkey))
    render inertia: "base/#{registration_surface}/identity/passkeys/edit", status:, props: {
      title: t("base.shared.identity.passkeys.title"),
      up_link: { label: t("actions.back"), href: path },
      form: {
        action: path,
        label: t("activerecord.attributes.user_passkey.description"),
        name: passkey.description,
        required: true,
        maxlength: nil,
        submit_label: t("actions.save"),
      },
      error_messages: (status == :unprocessable_content) ? [t("errors.messages.invalid_request")] : [],
    }
  end

  def passkey_step_up_evidence(actor)
    return current_step_up_evidence unless actor.is_a?(Client)

    StepUpEvidenceResolver.call(
      access_state: browser_rp_access_state, actor:, cell: RpCellBinding.fetch("rp_base_app"),
    )
  end

  def passkey_rename_evidence_current?(actor, evidence)
    return current_step_up_evidence.present? unless actor.is_a?(Client)

    StepUpEvidenceVerifier.call(evidence:, actor:, token: browser_rp_access_state.rp_session)
  end

  def passkey_relation(actor = identity_actor)
    case actor
    when Client then actor.client_passkeys.active
    when Operator then actor.staff_passkeys.active
    else raise ArgumentError, "unsupported passkey owner"
    end
  end

  def serialize_passkey(passkey)
    {
      public_id: passkey_reference(passkey),
      description: passkey.description,
      created_at: passkey.created_at&.iso8601,
      last_used_at: passkey.last_used_at&.iso8601,
      show_href: passkey_path(passkey_reference(passkey)),
    }
  end

  def passkey_index_component = "base/#{registration_surface}/identity/passkeys/index"

  def passkey_show_component = "base/#{registration_surface}/identity/passkeys/show"

  def passkey_show_props(error: nil)
    {
      title: t("base.shared.identity.passkeys.title"),
      description: @passkey.description,
      edit_link: { label: t("actions.edit"), href: edit_passkey_path(@passkey) },
      back_link: { label: t("actions.back"), href: passkeys_path },
      passkey: {
        description: @passkey.description,
        description_label: t("activerecord.attributes.user_passkey.description"),
        created_at: @passkey.created_at&.iso8601,
        last_used_at: @passkey.last_used_at&.iso8601,
      },
    }
  end

  def identity_path
    case registration_surface
    when "app" then base_app_identity_path(ri: params[:ri])
    when "org" then base_org_identity_path(ri: params[:ri])
    else raise ArgumentError, "unsupported passkey surface"
    end
  end

  def passkeys_path
    case registration_surface
    when "app" then base_app_identity_passkeys_path(ri: params[:ri])
    when "org" then base_org_identity_passkeys_path(ri: params[:ri])
    else raise ArgumentError, "unsupported passkey surface"
    end
  end

  def passkey_path(public_id)
    case registration_surface
    when "app" then base_app_identity_passkey_path(public_id, ri: params[:ri])
    when "org" then base_org_identity_passkey_path(public_id, ri: params[:ri])
    else raise ArgumentError, "unsupported passkey surface"
    end
  end

  def passkey_reference_attribute = :public_id

  def passkey_reference(passkey)
    case passkey
    when OperatorPasskey then passkey.external_id
    when ClientPasskey then passkey.public_id
    else raise ArgumentError, "unsupported passkey credential"
    end
  end

  def registration_surface
    raise NotImplementedError, "#{self.class} must define #registration_surface"
  end

  def identity_actor
    raise NotImplementedError, "#{self.class} must define #identity_actor"
  end

  def passkey_class
    raise NotImplementedError, "#{self.class} must define #passkey_class"
  end
end

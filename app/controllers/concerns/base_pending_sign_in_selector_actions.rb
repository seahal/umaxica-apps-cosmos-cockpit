# typed: false
# frozen_string_literal: true

module BasePendingSignInSelectorActions
  extend ActiveSupport::Concern
  include BasePendingSignInSelectionActions

  public

  def edit
    return redirect_to(pending_sign_in_path(:review), status: :see_other) if @pending_completion.state == "review"

    selection = @pending_completion.staging.selection
    return render_pending_confirmation(selection) if selection.present?

    candidates =
      pending_selection_options.map do |tuple|
        { key: Digest::SHA256.hexdigest(tuple.join("\0")),
          fields: pending_selection_fields(tuple),
          details: pending_selection_details(tuple), }
      end
    bootstrap =
      if candidates.empty? && pending_bootstrap_eligible?
        { action: pending_sign_in_path(:bootstrap), label: t("base.sign_in_completion.bootstrap") }
      end
    render_pending_sign_in(
      kind: "selection",
      title: pending_selection_title,
      description: t("base.sign_in_completion.selection_description"),
      action: pending_sign_in_path(:save_selection),
      submit_label: t("base.sign_in_completion.continue"),
      selection_label: t("base.sign_in_completion.selection_label"),
      empty_message: t("base.sign_in_completion.empty_selection"),
      candidates: candidates,
      bootstrap: bootstrap,
    )
  end

  def update
    persona_public_id = PersonaPublicIdResolver.call(params)
    tuple = pending_selection_keys.map { |key| (key == :persona_public_id) ? persona_public_id : params[key] }
    unless tuple.all?(String) && pending_selection_options.include?(tuple)
      return render plain: t("base.sign_in_completion.invalid_selection"), status: :unprocessable_content
    end

    pending_sign_in_writer.stage_selection!(
      completion: @pending_completion, revision: pending_revision,
      selection: tuple,
    )
    redirect_to(pending_sign_in_path(:selection), status: :see_other)
  rescue BaseSignInCompletionWriter::InvalidTransition
    render_pending_sign_in_unavailable(:conflict)
  end

  private

  def render_pending_confirmation(selection)
    render_pending_sign_in(
      kind: "confirmation",
      title: t("base.sign_in_completion.confirmation_title"),
      description: t("base.sign_in_completion.confirmation_description"),
      action: pending_sign_in_path(:completion),
      submit_label: t("base.sign_in_completion.confirm"),
      details: pending_selection_details(selection),
    )
  end

  def pending_selection_title
    if pending_sign_in_realm == :app
      t("base.sign_in_completion.app_selection_title")
    else
      t("base.sign_in_completion.org_selection_title")
    end
  end
end

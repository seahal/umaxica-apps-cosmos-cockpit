# typed: false
# frozen_string_literal: true

module BasePendingSignInReviewActions
  extend ActiveSupport::Concern

  public

  def edit
    return redirect_to(
      pending_sign_in_path(:selection),
      status: :see_other,
    ) unless @pending_completion.state == "review"

    items =
      @pending_completion.staging.review_values.map do |field, pair|
        {
          field: field,
          label: BaseExperienceOptionPresenter.field_label(field),
          account_value: BaseExperienceOptionPresenter.label(field, pair.fetch("account")),
          browser_value: BaseExperienceOptionPresenter.label(field, pair.fetch("browser")),
        }
      end
    render_pending_sign_in(
      kind: "review",
      title: t("base.sign_in_completion.review_title"),
      description: t("base.sign_in_completion.review_description"),
      action: pending_sign_in_path(:save_review),
      items: items,
      submit_label: t("base.sign_in_completion.continue"),
      skip_label: t("base.sign_in_completion.skip_review"),
      keep_label: t("base.sign_in_completion.keep_account_choice"),
      adopt_label: t("base.sign_in_completion.adopt_browser_choice"),
      account_label: t("base.sign_in_completion.account_choice"),
      browser_label: t("base.sign_in_completion.browser_choice"),
    )
  end

  def update
    return render_pending_sign_in_unavailable(:conflict) unless @pending_completion.state == "review"

    offered = @pending_completion.staging.review_values
    choices = params[:decisions]
    skip = [true, "true", "1"].include?(params[:skip])
    unless skip || (choices.is_a?(ActionController::Parameters) && choices.keys.sort == offered.keys.sort &&
        choices.values.all? { |decision| %w(keep adopt).include?(decision) })
      return render plain: t("base.sign_in_completion.invalid_review"), status: :unprocessable_content
    end

    review_values =
      if skip
        {}
      else
        offered.to_h { |field, values| [field, values.merge("decision" => choices[field])] }
      end
    pending_sign_in_writer.stage_review!(completion: @pending_completion, revision: pending_revision, review_values:)
    redirect_to(pending_sign_in_path(:selection), status: :see_other)
  rescue BaseSignInCompletionWriter::InvalidTransition
    render_pending_sign_in_unavailable(:conflict)
  end
end

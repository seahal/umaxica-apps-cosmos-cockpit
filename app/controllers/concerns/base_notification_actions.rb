# typed: false
# frozen_string_literal: true

module BaseNotificationActions
  extend ActiveSupport::Concern
  include ::BaseExperienceActions
  include ::ProblemDetailsRendering

  public

  def edit
    title = t("base.experience_cutover.web_push")
    choices = [
      { value: "unset", label: t("base.experience_cutover.web_push_unset"), disabled: true },
      { value: "enabled", label: t("base.experience_cutover.web_push_enabled") },
      { value: "disabled", label: t("base.experience_cutover.web_push_disabled") },
    ]
    form = cutover_form(url_for(action: :update, only_path: true), "web_push", read_notification, choices, title)
    render_cutover_page(
      kind: "select", title: t("base.experience_cutover.notifications"),
      back_link: cutover_back(experience_index_url), form: form,
    )
  end

  def show
    render json: { web_push: read_notification }
  end

  def update
    value = params[:web_push]
    if %w(enabled disabled).exclude?(value)
      if notification_api?
        render_preference_browser_api_invalid_fields(["/web_push"])
      else
        render plain: t("base.experience_cutover.invalid_choice"), status: :unprocessable_content
      end
      return
    end

    persist_notification(value)
    if notification_api?
      render json: { web_push: value }
    else
      redirect_to(url_for(action: :edit, only_path: true), status: :see_other)
    end
  end

  private

  def notification_api?
    controller_path.include?("/api/")
  end
end

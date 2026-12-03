# typed: false
# frozen_string_literal: true

module BaseExperienceItemActions
  extend ActiveSupport::Concern
  include ::BaseExperienceActions

  public

  def edit
    field = BaseExperienceActions::SCREENS.fetch(controller_name)
    title = experience_item_label(controller_name)
    choices =
      BaseExperienceResolver::OPTIONS.fetch(field).map do |value|
        { value: value, label: BaseExperienceOptionPresenter.label(field, value) }
      end
    value =
      if field == "screen"
        experience_values.fetch("screen", "standard")
      else
        BaseExperienceResolver.resolve(experience_values).fetch(field.to_sym)
      end
    value = PreferenceBase::THEME_OPTION_MAP.fetch(value) if field == "theme"
    form = cutover_form(url_for(action: :update, only_path: true), "value", value, choices, title)
    form[:applies_theme] = true if field == "theme"
    render_cutover_page(kind: "select", title: title, back_link: cutover_back(experience_index_url), form: form)
  end

  def update
    field = BaseExperienceActions::SCREENS.fetch(controller_name)
    value = params[:value]
    unless BaseExperienceResolver::OPTIONS.fetch(field).include?(value)
      render plain: t("base.experience_cutover.invalid_choice"), status: :unprocessable_content
      return
    end

    persist_experience(field, value)
    options = (field == "region") ? { ri: value } : {}
    redirect_to(url_for(action: :edit, only_path: true, **options), status: :see_other)
  rescue BrowserPreferenceReferenceWriter::InvalidReference
    clear_browser_reference(:experience)
    render plain: t("base.experience_cutover.invalid_choice"), status: :conflict
  end
end

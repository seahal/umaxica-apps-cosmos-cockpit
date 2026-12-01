# frozen_string_literal: true

module BaseExperienceOptionPresenter
  module_function

  def label(field, value)
    case field
    when "region" then region_label(value)
    when "screen" then screen_label(value)
    when "timezone" then timezone_label(value)
    else labels(field).fetch(value.to_sym)
    end
  end

  def field_label(field)
    case field
    when "date_format" then I18n.t("base.experience_cutover.items.calendar")
    when "time_format" then I18n.t("base.experience_cutover.items.clock")
    when "currency" then I18n.t("base.experience_cutover.items.currency")
    when "density" then I18n.t("base.experience_cutover.items.density")
    when "language" then I18n.t("base.experience_cutover.items.language")
    when "motion" then I18n.t("base.experience_cutover.items.motion")
    when "page_size" then I18n.t("base.experience_cutover.items.pagination")
    when "region" then I18n.t("base.experience_cutover.items.region")
    when "screen" then I18n.t("base.experience_cutover.items.screen")
    when "theme" then I18n.t("base.experience_cutover.items.theme")
    when "timezone" then I18n.t("base.experience_cutover.items.timezone")
    else raise ArgumentError, "unsupported Experience field"
    end
  end

  def labels(field)
    case field
    when "currency" then I18n.t("acme.app.preference.currency.options")
    when "date_format" then I18n.t("acme.app.preference.date_format.options")
    when "density" then I18n.t("acme.app.preference.density.options")
    when "language" then I18n.t("acme.app.preference.language.options")
    when "motion" then I18n.t("acme.app.preference.motion.options")
    when "page_size" then I18n.t("acme.app.preference.page_size.options")
    when "theme" then I18n.t("acme.app.preference.theme.options")
    when "time_format" then I18n.t("acme.app.preference.time_format.options")
    else raise ArgumentError, "unsupported Experience field"
    end
  end

  def region_label(value)
    case value
    when "jp" then I18n.t("base.experience_cutover.japan")
    when "us" then I18n.t("base.experience_cutover.united_states")
    else raise ArgumentError, "unsupported Experience region"
    end
  end

  def screen_label(value)
    raise ArgumentError, "unsupported Experience screen" unless value == "standard"

    I18n.t("base.experience_cutover.standard_screen")
  end

  def timezone_label(value)
    I18n.t("acme.app.preference.locale.edit.timezone_options").fetch(value.upcase.tr("/", "_").to_sym)
  end
end

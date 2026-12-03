# typed: false
# frozen_string_literal: true

module BaseExperienceActions
  extend ActiveSupport::Concern

  SCREENS = {
    "calendars" => "date_format",
    "clocks" => "time_format",
    "currencies" => "currency",
    "densities" => "density",
    "languages" => "language",
    "motions" => "motion",
    "paginations" => "page_size",
    "regions" => "region",
    "screens" => "screen",
    "themes" => "theme",
    "timezones" => "timezone",
  }.freeze

  private

  def persist_experience(field, value)
    if account_experience_target?
      with_account_experience_writer do
        record = account_experience_model.create_or_find_by!(actor_id: experience_actor_id)
        record.with_lock do
          @experience_values = BaseExperienceResolver.update(record.explicit_values, field, value)
          record.update!(explicit_values: @experience_values)
        end
      end
    else
      result =
        browser_reference(:experience).save!(ttl: BaseExperienceContext::BROWSER_TTL) do |current|
          { explicit_values: BaseExperienceResolver.update(current&.explicit_values || {}, field, value) }
        end
      @experience_values = result.record.explicit_values
      issue_browser_reference(:experience, result)
    end
    publish_base_display_snapshot
  end

  def reset_experience
    if account_experience_target?
      with_account_experience_writer do
        record = account_experience_model.find_by(actor_id: experience_actor_id)
        record&.with_lock { record.update!(explicit_values: {}) }
      end
    else
      browser_reference(:experience).reset!
      clear_browser_reference(:experience)
    end
    @experience_values = {}
    publish_base_display_snapshot
  end

  def read_notification
    with_account_experience_writer do
      account_notification_model.find_by(actor_id: experience_actor_id)&.web_push_state || "unset"
    end
  end

  def persist_notification(value)
    with_account_experience_writer do
      record = account_notification_model.create_or_find_by!(actor_id: experience_actor_id)
      record.with_lock { record.update!(web_push_state: value) }
    end
  end

  def account_experience_target?
    self.class::EXPERIENCE_ADMISSION == :identity
  end

  def experience_index_url
    scope = account_experience_target? ? "identity" : "guest"
    cutover_url("#{scope}/experiences")
  end

  def cutover_url(controller, action = "show", **)
    url_for(controller: "/base/#{experience_realm}/#{controller}", action: action, only_path: true, **)
  end

  def render_cutover_page(**props)
    render inertia: "base/#{experience_realm}/experience/settings", props: props
  end

  def experience_title
    if account_experience_target?
      t("base.experience_cutover.account_experience")
    else
      t("base.experience_cutover.browser_experience")
    end
  end

  def cutover_link(key, label, href)
    { key: key, label: label, href: href }
  end

  def cutover_back(href)
    { label: t("base.experience_cutover.back"), href: href }
  end

  def cutover_reset(action)
    {
      action: action,
      label: t("base.experience_cutover.reset"),
      confirmation_label: t("base.experience_cutover.reset_confirmation"),
      submitting_label: t("base.experience_cutover.resetting"),
    }
  end

  def cutover_form(action, field, value, choices, title)
    {
      action: action,
      field: field,
      value: value,
      choices: choices,
      label: title,
      submit_label: t("base.experience_cutover.save"),
      submitting_label: t("base.experience_cutover.submitting"),
    }
  end

  def experience_item_label(item)
    case item
    when "calendars" then t("base.experience_cutover.items.calendar")
    when "clocks" then t("base.experience_cutover.items.clock")
    when "currencies" then t("base.experience_cutover.items.currency")
    when "densities" then t("base.experience_cutover.items.density")
    when "languages" then t("base.experience_cutover.items.language")
    when "motions" then t("base.experience_cutover.items.motion")
    when "paginations" then t("base.experience_cutover.items.pagination")
    when "regions" then t("base.experience_cutover.items.region")
    when "screens" then t("base.experience_cutover.items.screen")
    when "themes" then t("base.experience_cutover.items.theme")
    when "timezones" then t("base.experience_cutover.items.timezone")
    end
  end
end

# typed: false
# frozen_string_literal: true

module BaseExperienceIndexActions
  extend ActiveSupport::Concern
  include ::BaseExperienceActions

  public

  def show
    if account_experience_target?
      render_cutover_page(
        kind: "index", title: experience_title, groups: account_experience_groups,
        back_link: {
          label: t("base.shared.identity.up_link"),
          href: public_send("base_#{experience_realm}_identity_path", ri: params[:ri]),
        },
      )
    else
      links = experience_links("guest", BaseExperienceActions::SCREENS.keys) + browser_settings_links
      render_cutover_page(
        kind: "index", title: experience_title, screens: links, reset: cutover_reset(experience_index_url),
      )
    end
  end

  def edit
    render_cutover_page(
      kind: "reset", title: t("base.experience_cutover.reset_account_title"),
      description: t("base.experience_cutover.reset_account_description"),
      back_link: cutover_back(experience_index_url), reset: cutover_reset(experience_index_url),
    )
  end

  def destroy
    reset_experience
    redirect_to(experience_index_url, status: :see_other)
  end

  private

  def account_experience_groups
    [
      {
        label: t("base.experience_cutover.groups.region"),
        items: experience_links("identity", %w(regions)),
      },
      {
        label: t("base.experience_cutover.groups.regional_formats"),
        items: experience_links("identity", %w(languages timezones calendars clocks currencies)),
      },
      {
        label: t("base.experience_cutover.groups.display"),
        items: experience_links("identity", %w(themes densities motions screens paginations)),
      },
      {
        label: t("base.experience_cutover.groups.browser"), items: [browser_settings_link],
      },
      {
        label: t("base.experience_cutover.groups.notifications"),
        items: [cutover_link(
          "notification", t("base.experience_cutover.notifications"), cutover_url("identity/notifications", "edit"),
        )],
      },
      {
        label: t("base.experience_cutover.groups.reset"),
        items: [cutover_link(
          "reset", t("base.experience_cutover.reset_account_title"), cutover_url("identity/experiences", "edit"),
        )],
      },
    ]
  end

  def experience_links(scope, items)
    items.map do |item|
      cutover_link(item, experience_item_label(item), cutover_url("#{scope}/experience/#{item}", "edit"))
    end
  end

  def browser_settings_link
    cutover_link("browser", t("base.experience_cutover.browser_settings"), cutover_url("browsers"))
  end

  def browser_settings_links
    [
      browser_settings_link,
      cutover_link("consent", t("base.experience_cutover.consent"), cutover_url("browser/consents")),
      cutover_link("affinity", t("base.experience_cutover.affinity"), cutover_url("browser/affinities")),
    ]
  end
end

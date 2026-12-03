# typed: false
# frozen_string_literal: true

module BaseBrowserSettingsActions
  extend ActiveSupport::Concern
  include ::BaseExperienceActions

  public

  def show
    links = [
      cutover_link("consent", t("base.experience_cutover.consent"), cutover_url("browser/consents")),
      cutover_link("affinity", t("base.experience_cutover.affinity"), cutover_url("browser/affinities")),
    ]
    back_link = cutover_back(base_app_dashboard_path(ri: params[:ri])) if experience_realm == :app
    render_cutover_page(
      kind: "index", title: t("base.experience_cutover.browser_settings"), screens: links, back_link: back_link,
    )
  end
end

# typed: false
# frozen_string_literal: true

module BaseAffinityActions
  extend ActiveSupport::Concern
  include ::BaseExperienceActions

  public

  def show
    render_cutover_page(
      kind: "index", title: t("base.experience_cutover.affinity"),
      screens: [cutover_link(
        "reset", t("base.experience_cutover.reset_affinity_title"), cutover_url("browser/affinities", "edit"),
      )],
      description: t("base.experience_cutover.affinity_description"),
      back_link: cutover_back(cutover_url("browsers")),
    )
  end

  def edit
    target = cutover_url("browser/affinities")
    render_cutover_page(
      kind: "reset", title: t("base.experience_cutover.reset_affinity_title"),
      description: t("base.experience_cutover.affinity_description"),
      back_link: cutover_back(target), reset: cutover_reset(target),
    )
  end

  def destroy
    browser_reference(:affinity).reset!
    clear_browser_reference(:affinity)
    redirect_to(cutover_url("browser/affinities"), status: :see_other)
  end
end

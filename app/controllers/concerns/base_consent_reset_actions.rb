# typed: false
# frozen_string_literal: true

module BaseConsentResetActions
  extend ActiveSupport::Concern
  include ::BaseExperienceActions

  public

  def show
    target = cutover_url("browser/consents")
    render_cutover_page(
      kind: "reset", title: t("base.experience_cutover.reset_consent_title"),
      description: t("base.experience_cutover.reset_consent_description"),
      back_link: cutover_back(target), reset: cutover_reset(target),
    )
  end
end

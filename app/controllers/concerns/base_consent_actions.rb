# typed: false
# frozen_string_literal: true

module BaseConsentActions
  extend ActiveSupport::Concern
  include ::BaseExperienceActions
  include ::PreferenceWebCookieEndpoint
  include ::ProblemDetailsRendering

  public

  def show
    if consent_api?
      render json: { show_banner: experience_consent.nil? }
      return
    end

    title = t("base.experience_cutover.consent")
    render_cutover_page(
      kind: "index", title: title, back_link: cutover_back(cutover_url("browsers")),
      screens: [
        cutover_link("edit", t("base.experience_cutover.edit_consent"), cutover_url("browser/consents", "edit")),
        cutover_link("reset", t("base.experience_cutover.reset_consent_title"), cutover_url("browser/consent/resets")),
      ],
    )
  end

  def edit
    options = {
      functional: t("base.experience_cutover.consent_functional"),
      performant: t("base.experience_cutover.consent_performance"),
      targetable: t("base.experience_cutover.consent_targeting"),
    }
    receipt = experience_consent
    categories =
      options.map do |key, label|
        { key: key, label: label, value: receipt ? receipt[key] : false }
      end
    render_cutover_page(
      kind: "consent", title: t("base.experience_cutover.consent"),
      description: t("base.experience_cutover.consent_description"),
      back_link: cutover_back(cutover_url("browser/consents")),
      consent_form: {
        action: cutover_url("browser/consents", "update"),
        scope: "cookie",
        necessary_label: t("base.experience_cutover.consent_necessary"),
        categories: categories,
        submit_label: t("base.experience_cutover.save"),
        submitting_label: t("base.experience_cutover.submitting"),
      },
    )
  end

  def update
    result = cookie_consent_request
    if result.fetch(:invalid_pointers).any?
      if consent_api?
        render_preference_browser_api_invalid_fields(result.fetch(:invalid_pointers))
      else
        render plain: t("base.experience_cutover.invalid_choice"), status: :unprocessable_content
      end
      return
    end
    choice = result.fetch(:attrs)
    unless choice.fetch(:consented)
      choice = default_cookie_consent_attrs(false)
    end
    saved =
      browser_reference(:consent).save!(ttl: BaseExperienceContext::BROWSER_TTL, retain_history: true) do
        choice.merge(policy_version: BaseExperienceContext::CONSENT_POLICY_VERSION, decided_at: Time.current)
      end
    issue_browser_reference(:consent, saved)
    if consent_api?
      render json: { cookie: choice }
    else
      redirect_to(cutover_url("browser/consents", "edit"), status: :see_other)
    end
  rescue BrowserPreferenceReferenceWriter::InvalidReference
    clear_browser_reference(:consent)
    consent_refusal(:authorization_denied, :conflict)
  end

  def destroy
    browser_reference(:consent).reset!
    clear_browser_reference(:consent)
    redirect_to(cutover_url("browser/consents"), status: :see_other)
  end

  private

  def consent_api?
    controller_path.include?("/api/")
  end

  def consent_refusal(problem, status)
    if consent_api?
      render_problem(problem)
    else
      render plain: t("base.experience_cutover.invalid_choice"), status: status
    end
  end
end

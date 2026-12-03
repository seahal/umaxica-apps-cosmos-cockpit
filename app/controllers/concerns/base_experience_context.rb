# typed: false
# frozen_string_literal: true

module BaseExperienceContext
  extend ActiveSupport::Concern

  include ::DisplaySnapshotCookie

  BROWSER_TTL = 180.days
  CONSENT_POLICY_VERSION = "1"
  COOKIES = {
    experience: "__Host-experience", consent: "__Host-consent", affinity: "__Host-affinity",
  }.freeze

  public

  def cookie_context
    values = experience_values
    {
      ri: values["region"],
      lx: values["language"],
      tz: values["timezone"],
      ct: theme_short_code(values["theme"]),
      cu: values["currency"],
      df: values["date_format"],
      tf: values["time_format"],
      mo: values["motion"],
      dn: values["density"],
      ps: values["page_size"],
    }.compact
  end

  private

  def experience_signed_in?
    experience_realm != :com && logged_in?
  end

  def experience_values
    return @experience_values if defined?(@experience_values)

    signed_in = experience_signed_in?
    return {} if performed?

    @experience_values =
      if signed_in
        with_account_experience_writer do
          account_experience_model.find_by(actor_id: experience_actor_id)&.explicit_values || {}
        end
      else
        browser_reference(:experience).read&.explicit_values || {}
      end
  end

  def experience_actor_id
    current_resource.id
  end

  def account_experience_model
    case experience_realm
    when :app then AppAccountExperience
    when :org then OrgAccountExperience
    end
  end

  def account_notification_model
    case experience_realm
    when :app then AppAccountNotification
    when :org then OrgAccountNotification
    end
  end

  def with_account_experience_writer(&)
    account_experience_model.connection_class_for_self.connected_to(role: :writing, &)
  end

  def browser_reference(unit)
    BrowserPreferenceReferenceWriter.new(
      model: browser_experience_model(unit), host: request.host.downcase,
      reference: cookies[COOKIES.fetch(unit)],
    )
  end

  def browser_experience_model(unit)
    case [experience_realm, unit]
    when [:app, :experience] then AppBrowserExperience
    when [:com, :experience] then ComBrowserExperience
    when [:org, :experience] then OrgBrowserExperience
    when [:app, :consent] then AppBrowserConsent
    when [:com, :consent] then ComBrowserConsent
    when [:org, :consent] then OrgBrowserConsent
    when [:app, :affinity] then AppBrowserAffinity
    when [:com, :affinity] then ComBrowserAffinity
    when [:org, :affinity] then OrgBrowserAffinity
    else raise ArgumentError, "unknown browser preference model"
    end
  end

  def issue_browser_reference(unit, result)
    cookies[COOKIES.fetch(unit)] = {
      value: result.reference,
      secure: true,
      httponly: true,
      path: "/",
      same_site: :lax,
      expires: result.record.expires_at,
    }
  end

  def clear_browser_reference(unit)
    cookies.delete(COOKIES.fetch(unit), secure: true, httponly: true, path: "/", same_site: :lax)
  end

  def resolved_current_preference(_resource)
    values = BaseExperienceResolver.resolve(experience_values, requested_context)
    values[:theme] = normalize_theme(values.fetch(:theme))
    Actor::Preference.new(**values, cookie: experience_analytics_consent)
  end

  def refresh_base_display_snapshot
    return unless request.get? && response.media_type == "text/html" && response.successful?

    publish_base_display_snapshot
  end

  def publish_base_display_snapshot
    if experience_values.empty?
      clear_display_snapshot!(realm: experience_realm)
    else
      write_display_snapshot!(realm: experience_realm, values: experience_values)
    end
  end

  def set_color_theme
    @color_theme = normalize_theme(Actor.preferences.theme)
  end

  def experience_analytics_consent
    return Actor::Preference::NULL_COOKIE unless request.get? && request.format.html? && !request_format_json?

    receipt = experience_consent
    return Actor::Preference::NULL_COOKIE unless receipt&.consented

    Actor::Preference::Cookie.new(
      consented: receipt.consented,
      functional: receipt.functional,
      performant: receipt.performant,
      targetable: receipt.targetable,
      consent_version: receipt.policy_version,
      consented_at: receipt.decided_at,
    )
  end

  def experience_consent
    return @experience_consent if defined?(@experience_consent)

    receipt = browser_reference(:consent).read
    @experience_consent = receipt if receipt&.policy_version == CONSENT_POLICY_VERSION
    @experience_consent ||= nil
  end
end

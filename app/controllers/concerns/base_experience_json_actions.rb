# typed: false
# frozen_string_literal: true

module BaseExperienceJsonActions
  extend ActiveSupport::Concern
  include ::BaseExperienceActions
  include ::ProblemDetailsRendering

  public

  def show
    render json: { theme: normalize_theme(BaseExperienceResolver.resolve(experience_values).fetch(:theme)) }
  end

  def update
    value = params[:theme]
    theme = canonical_theme_option_id(value) if value.is_a?(String)
    return render_preference_browser_api_invalid_fields(["/theme"]) unless theme

    persist_experience("theme", theme)
    render json: { theme: theme_short_code(theme) }
  rescue BrowserPreferenceReferenceWriter::InvalidReference
    clear_browser_reference(:experience)
    render_problem(:authorization_denied)
  end
end

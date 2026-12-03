# typed: false
# frozen_string_literal: true

module BaseExperienceApi
  extend ActiveSupport::Concern
  include ::PreferenceBrowserApi

  class_methods do
    def base_experience_api!
      rescue_from(ActionDispatch::Http::Parameters::ParseError, with: :render_preference_browser_api_malformed_body)
      rescue_from(ActionController::InvalidCrossOriginRequest, with: :render_preference_browser_api_csrf_failure)
    end
  end

  public

  def resolve_param_context
    set_preference_browser_api_no_store!
    enforce_api_acceptable_response_type!
    return if performed?

    enforce_api_request_media_type!
    super unless performed?
  end

  private

  def request_format_json? = true
end

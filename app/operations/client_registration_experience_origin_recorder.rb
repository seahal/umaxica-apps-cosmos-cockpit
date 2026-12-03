# typed: false
# frozen_string_literal: true

class ClientRegistrationExperienceOriginRecorder
  def self.call(registration:, host:, browser_reference:)
    return unless host.is_a?(String) && browser_reference.is_a?(String) &&
      /\A[A-Za-z0-9_-]{43}\z/.match?(browser_reference)

    digest = Digest::SHA256.digest(browser_reference)
    active =
      AppSettingRecord.connected_to(role: :writing) do
        AppBrowserExperience.active_reference(
          host:, reference_digest: digest,
          now: AppBrowserExperience.database_now,
        )
          .exists?
      end
    return unless active

    ClientRegistrationExperienceOrigin.create!(registration:, host:, experience_reference_digest: digest)
  rescue ActiveRecord::ConnectionNotEstablished, ActiveRecord::ConnectionFailed => e
    Rails.logger.warn(JitLogEvent.format("registration_experience_unavailable", error_class: e.class.name))
    nil
  end

  public_class_method :call
end

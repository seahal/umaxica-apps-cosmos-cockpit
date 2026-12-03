# frozen_string_literal: true

# Why a NORMAL actor has no usable Step-Up method. Callers render the matching guidance and do not
# start an Access enrollment. A temporary Email OTP lock is not the same outcome as a lost method.
class StepUpUnavailableCauseQuery
  class << self
    public

    def call(actor:, session:, available_methods:)
      return if available_methods.any?

      return :email_temporarily_locked if email_only_temporarily_locked?(actor)
      if StepUpBootstrapEligibilityQuery.call(actor:) && !session.first_method_bootstrap_allowed?(actor:)
        return :resign_in_for_first_method
      end

      :recovery
    end

    private

    def email_only_temporarily_locked?(actor)
      return false unless actor.is_a?(Client)
      return false unless StepUpConfiguredMethodsQuery.call(actor) == [:email_otp]

      now = Client.database_now
      actor.client_emails.effective_binding
        .where(user_email_status_id: AuthMethodGuard::VERIFIED_EMAIL_STATUSES)
        .where("discard_at > ?", now)
        .exists?(["step_up_otp_locked_until > ?", now])
    end
  end
end

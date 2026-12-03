# frozen_string_literal: true

module Email::App
  class StepUpMailer < ApplicationMailer
    default from: -> { Rails.configuration.x.development_step_up_smtp_from.presence || "alert@umaxica.app" }

    public

    def code
      mail(
        to: params.fetch(:address),
        subject: t("sign.step_up_email.subject"),
        delivery_method_options: Rails.configuration.x.development_step_up_smtp,
      ) do |format|
        format.text { render plain: t("sign.step_up_email.body", code: params.fetch(:otp_code)) }
      end
    end
  end
end

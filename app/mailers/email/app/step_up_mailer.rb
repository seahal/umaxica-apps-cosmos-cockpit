# frozen_string_literal: true

module Email::App
  class StepUpMailer < ApplicationMailer
    default from: "alert@umaxica.app"

    public

    def code
      mail(to: params.fetch(:address), subject: t("sign.step_up_email.subject")) do |format|
        format.text { render plain: t("sign.step_up_email.body", code: params.fetch(:otp_code)) }
      end
    end
  end
end

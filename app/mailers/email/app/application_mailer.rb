# typed: false
# frozen_string_literal: true

module Email::App
  class ApplicationMailer < ActionMailer::Base
    include PromotionalEmailUnsubscribeHeaders
    include SafePromotionalCtaUrl

    layout "mailer/app/mailer"
  end
end

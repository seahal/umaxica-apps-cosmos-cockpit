# typed: false
# frozen_string_literal: true

module Email::Org
  class ApplicationMailer < ActionMailer::Base
    include PromotionalEmailUnsubscribeHeaders
    include SafePromotionalCtaUrl

    layout "mailer/org/mailer"
  end
end

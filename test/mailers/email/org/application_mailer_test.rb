# typed: false
# frozen_string_literal: true

# rubocop:disable Rails/I18nLocaleTexts

require "test_helper"
# require "helpers/global_test_support"

class Email::Org::ApplicationMailerTest < ActionMailer::TestCase
  test "leaves the sender to the concrete mailer" do
    assert_nil Email::Org::ApplicationMailer.default[:from]
  end

  test "uses organization mailer layout" do
    assert_equal "mailer/org/mailer", Email::Org::ApplicationMailer._layout
  end

  test "sets promotional unsubscribe headers when requested" do
    operator = operators(:one)
    email_record = OperatorEmail.create!(
      staff: operator,
      address: "mailer-operator-#{SecureRandom.hex(4)}@example.com",
      staff_identity_email_status_id: OperatorEmailStatus::VERIFIED,
      confirm_policy: "1",
    )

    mailer =
      Class.new(Email::Org::ApplicationMailer) do
        define_method(:sample) do
          set_promotional_unsubscribe_headers(params.fetch(:email_record))
          mail(to: "operator@example.com", subject: "Operator Sample") do |format|
            format.text { render plain: "hello" }
          end
        end
      end

    email = mailer.with(email_record: email_record).sample
    expected_url = Rails.application.routes.url_helpers.base_org_preference_email_url(
      email_record,
      token: email_record.promotional_unsubscribe_token,
      host: Rails.configuration.x.boot_config.fetch(:hosts).base_staff.host,
    )

    assert_equal "<#{expected_url}>", email["List-Unsubscribe"].value
    assert_equal "List-Unsubscribe=One-Click", email["List-Unsubscribe-Post"].value
  end
end

# rubocop:enable Rails/I18nLocaleTexts

# frozen_string_literal: true

require "test_helper"

class ClientRegistrationStartEnforcementTest < ActiveSupport::TestCase
  %w(email telephone).each do |method|
    test "registration start refuses a blocked #{method} before creating a pending registration" do
      identifier =
        if method == "email"
          "h1-blocked-#{SecureRandom.hex(8)}@example.test"
        else
          "+8190#{SecureRandom.random_number(10**8).to_s.rjust(8, "0")}"
        end
      enforcement_case = AppEnforcementCase.create!(
        kind: "permanent_ban",
        duration_mode: "permanent",
        visibility: "visible",
        release_mode: "break_glass_only",
        effective_at: 1.hour.ago,
        reason_code: "abuse",
        principal_public_id: clients(:one).public_id,
        applied_by_operator_public_id: operators(:one).public_id,
      )
      AppEnforcementIdentifierEffect.public_send(
        "build_for_#{method}", value: identifier, enforcement_case:,
                               effective_at: 1.hour.ago, registration_blocked: true,
      ).save!

      claims = {
        "mth" => method,
        "idf" => identifier,
        "bdt" => "1990-01-01",
        "exp" => ClientRegistration.database_now.to_i + 120,
        "jti" => SecureRandom.uuid,
        "cer" => SecureRandom.urlsafe_base64(32),
      }
      result = nil
      assert_no_difference ["ClientRegistration.count", "Client.count", "ClientEmail.count", "ClientTelephone.count"] do
        result = ClientRegistrationStartCommitter.call!(
          claims:, browser_secret_digest: nil, new_browser_secret_digest: SecureRandom.hex(32),
        )
      end

      assert_equal "ineligible", result.reason
      assert_nil result.registration
    end
  end
end

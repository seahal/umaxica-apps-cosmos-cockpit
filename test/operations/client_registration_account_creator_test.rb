# frozen_string_literal: true

require "test_helper"

class ClientRegistrationAccountCreatorTest < ActiveSupport::TestCase
  test "email registration refuses an unexpected passkey before writing any account data" do
    registration = ClientRegistration.new(method_id: ClientRegistrationCompletionMethod::IDS.fetch("email"))
    credential = ClientRegistrationAccountCreator::Credential.new(
      credential_id: "fixture", public_key: "fixture", sign_count: 0,
      backup_eligible: false, backed_up: false, signed_record: nil,
    )

    assert_no_difference ["Client.count", "ClientEmail.count", "ClientPasskey.count"] do
      ClientRegistration.transaction do
        error =
          assert_raises(ArgumentError) do
            ClientRegistrationAccountCreator.call!(registration:, credential:)
          end

        assert_equal "registration does not accept a passkey", error.message
      end
    end
  end
end

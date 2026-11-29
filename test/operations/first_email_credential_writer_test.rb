# frozen_string_literal: true

require "test_helper"

class FirstEmailCredentialWriterTest < ActiveSupport::TestCase
  test "a proven first address is verified, bound and audited atomically; another owner cannot take it" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    other = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    email = "first-#{SecureRandom.hex(6)}@example.test"
    reference = PublicId.generate
    contact = actor.with_lock { FirstEmailCredentialWriter.call!(actor:, email:, operation_ref: reference) }

    assert_equal actor.id, contact.user_id
    assert_predicate contact, :binding_effective?
    assert_equal ClientEmailStatus::VERIFIED, contact.user_email_status_id
    assert ClientContactAuditOutbox.exists?(
      contact_ref: contact.public_id, event_name: "finalized",
      operation_ref: reference, actor_ref: actor.public_id,
    )
    assert_no_difference ["ClientEmail.count", "ClientContactAuditOutbox.count"] do
      assert_nil other.with_lock {
        FirstEmailCredentialWriter.call!(actor: other, email:, operation_ref: PublicId.generate)
      }
    end
  end
end

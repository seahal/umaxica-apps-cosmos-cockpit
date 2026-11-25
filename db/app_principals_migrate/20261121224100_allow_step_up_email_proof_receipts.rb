# frozen_string_literal: true

class AllowStepUpEmailProofReceipts < ActiveRecord::Migration[8.2]
  TABLE = :client_authentication_proof_receipts
  CONSTRAINT = "chk_client_authentication_proof_receipts_operation"
  EXISTING = %w(credential_lookup credential_commit registration_start registration_credential social_authentication
                email_authentication_lookup email_authentication_commit registration_cancellation secret_authentication step_up_totp_verify).freeze

  def up
    replace_constraint(EXISTING + ["step_up_email_deliver"])
  end

  def down
    if select_value("SELECT 1 FROM client_authentication_proof_receipts WHERE operation = 'step_up_email_deliver' LIMIT 1")
      raise ActiveRecord::IrreversibleMigration, "Retain step-up email receipts until they expire"
    end

    replace_constraint(EXISTING)
  end

  private

  def replace_constraint(operations)
    remove_check_constraint(TABLE, name: CONSTRAINT)
    values = operations.map { |operation| connection.quote(operation) }.join(", ")
    add_check_constraint(TABLE, "operation IN (#{values})", name: CONSTRAINT, validate: false)
  end
end

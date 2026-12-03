# frozen_string_literal: true

class ValidateRegistrationCancellationProofReceipts < ActiveRecord::Migration[8.2]
  def up
    validate_check_constraint(
      :client_authentication_proof_receipts,
      name: "chk_client_authentication_proof_receipts_operation",
    )
  end

  def down
    # The preceding migration replaces this constraint during rollback.
  end
end

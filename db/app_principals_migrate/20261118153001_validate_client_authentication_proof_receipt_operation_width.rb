# frozen_string_literal: true

class ValidateClientAuthenticationProofReceiptOperationWidth < ActiveRecord::Migration[8.2]
  def change
    validate_check_constraint(
      :client_authentication_proof_receipts,
      name: "chk_client_authentication_proof_receipts_operation",
    )
  end
end

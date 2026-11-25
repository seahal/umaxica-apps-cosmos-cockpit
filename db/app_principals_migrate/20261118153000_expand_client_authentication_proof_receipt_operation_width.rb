# frozen_string_literal: true

class ExpandClientAuthenticationProofReceiptOperationWidth < ActiveRecord::Migration[8.2]
  def up
    remove_check_constraint(
      :client_authentication_proof_receipts,
      name: "chk_client_authentication_proof_receipts_operation",
    )
    change_column(:client_authentication_proof_receipts, :operation, :string, limit: 32)
    add_check_constraint(
      :client_authentication_proof_receipts,
      "operation IN ('credential_lookup', 'credential_commit', 'registration_start', 'registration_credential')",
      name: "chk_client_authentication_proof_receipts_operation",
      validate: false,
    )
  end

  def down
    remove_check_constraint(
      :client_authentication_proof_receipts,
      name: "chk_client_authentication_proof_receipts_operation",
    )
    raise ActiveRecord::IrreversibleMigration unless
      select_value("SELECT 1 FROM client_authentication_proof_receipts WHERE char_length(operation) > 16 LIMIT 1")

    change_column(:client_authentication_proof_receipts, :operation, :string, limit: 16)
    add_check_constraint(
      :client_authentication_proof_receipts,
      "operation IN ('credential_lookup', 'credential_commit')",
      name: "chk_client_authentication_proof_receipts_operation",
    )
  end
end

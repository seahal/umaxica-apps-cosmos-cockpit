# frozen_string_literal: true

class CreateClientAuthenticationProofReceipts < ActiveRecord::Migration[8.2]
  def change
    create_table(:client_authentication_proof_receipts) do |t|
      t.string(:jti_digest, null: false, limit: 64)
      t.string(:operation, null: false, limit: 32)
      t.datetime(:expires_at, null: false)
      t.datetime(:created_at, null: false)
    end

    add_index(:client_authentication_proof_receipts, :jti_digest, unique: true)
    add_index(:client_authentication_proof_receipts, :expires_at)
    add_check_constraint(
      :client_authentication_proof_receipts,
      "char_length(jti_digest) = 64",
      name: "chk_client_authentication_proof_receipts_digest",
    )
    add_check_constraint(
      :client_authentication_proof_receipts,
      "operation IN ('credential_lookup', 'credential_commit', 'registration_start', 'registration_credential')",
      name: "chk_client_authentication_proof_receipts_operation",
    )
  end
end

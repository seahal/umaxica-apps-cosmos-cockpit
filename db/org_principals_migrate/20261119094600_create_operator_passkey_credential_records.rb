# frozen_string_literal: true

class CreateOperatorPasskeyCredentialRecords < ActiveRecord::Migration[8.2]
  def change
    create_table(:operator_passkey_credential_records) do |t|
      t.references(:operator_passkey, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true })
      t.text(:credential_record_jwt, null: false)
      t.string(:credential_record_digest, null: false, limit: 64)
      t.integer(:version, null: false)
      t.datetime(:created_at, null: false)
    end

    add_index(
      :operator_passkey_credential_records, :credential_record_digest, unique: true,
                                                                     name: "idx_operator_passkey_credential_records_digest",
    )
    add_check_constraint(
      :operator_passkey_credential_records,
      "char_length(credential_record_digest) = 64",
      name: "chk_operator_passkey_credential_records_digest",
    )
    add_check_constraint(
      :operator_passkey_credential_records,
      "version = 1 AND char_length(credential_record_jwt) BETWEEN 1 AND 16384",
      name: "chk_operator_passkey_credential_records_shape",
    )
  end
end

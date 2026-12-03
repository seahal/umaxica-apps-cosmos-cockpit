# frozen_string_literal: true

# Withdrawal data exports. The generated document lives in its own row so the request lifecycle
# never encodes "not generated yet" as a NULL payload; withdrawing an export deletes that row.
class CreateClientWithdrawalExports < ActiveRecord::Migration[8.2]
  def change
    create_table :client_withdrawal_exports do |t|
      t.string :public_id, limit: 21, null: false
      t.references :client, null: false, foreign_key: true
      t.references :client_withdrawal_confirmation, null: false, foreign_key: true
      t.string :status, null: false
      t.datetime :requested_at, null: false
      t.datetime :status_changed_at, null: false
      t.timestamps
    end

    add_index :client_withdrawal_exports, :public_id, unique: true
    # At most one export per withdrawal may be requested, generating or ready at a time.
    add_index :client_withdrawal_exports, :client_withdrawal_confirmation_id,
              unique: true, where: "status IN ('requested', 'generating', 'ready')",
              name: "index_client_withdrawal_exports_one_open_per_confirmation"
    add_check_constraint :client_withdrawal_exports, "char_length(public_id) = 21",
                         name: "chk_client_withdrawal_exports_pid"
    add_check_constraint :client_withdrawal_exports,
                         "status IN ('requested', 'generating', 'ready', 'failed', 'withdrawn')",
                         name: "chk_client_withdrawal_exports_status"

    create_table :client_withdrawal_export_files do |t|
      t.references :client_withdrawal_export, null: false, foreign_key: true, index: { unique: true }
      t.text :payload, null: false
      t.integer :byte_size, null: false
      t.string :sha256, null: false
      t.timestamps
    end

    add_check_constraint :client_withdrawal_export_files, "byte_size > 0",
                         name: "chk_client_withdrawal_export_files_byte_size"
  end
end

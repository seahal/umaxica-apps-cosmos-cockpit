# frozen_string_literal: true

class CreateClientSecretManagementReceipts < ActiveRecord::Migration[8.2]
  def change
    create_table(:client_secret_management_receipts) do |t|
      t.string(:intent_ref, null: false, limit: 21, index: { unique: true })
      t.references(:client, null: false, foreign_key: true)
      t.string(:action, null: false, limit: 12)
      t.string(:target_ref, null: false, limit: 36)
      t.timestamptz(:committed_at, null: false)
      t.check_constraint(
        "action IN ('reserve', 'present', 'confirm', 'cancel', 'reattempt', 'rename', 'revoke')",
        name: "chk_secret_management_receipt_action",
      )
      t.check_constraint("length(target_ref) > 0", name: "chk_secret_management_receipt_target")
    end
  end
end

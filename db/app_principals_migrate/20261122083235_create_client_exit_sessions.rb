# frozen_string_literal: true

# Server-side exit portal credentials. Each row belongs to one confirmed withdrawal, so a
# credential from an earlier withdrawal never authenticates a later one.
class CreateClientExitSessions < ActiveRecord::Migration[8.2]
  def change
    create_table :client_exit_sessions do |t|
      t.string :public_id, limit: 21, null: false
      t.references :client, null: false, foreign_key: true
      t.references :client_withdrawal_confirmation, null: false, foreign_key: true
      t.binary :token_digest, null: false
      t.string :status, null: false
      t.datetime :expires_at, null: false
      t.datetime :status_changed_at, null: false
      t.timestamps
    end

    add_index :client_exit_sessions, :public_id, unique: true
    add_index :client_exit_sessions, :token_digest, unique: true
    add_check_constraint :client_exit_sessions, "char_length(public_id) = 21",
                         name: "chk_client_exit_sessions_pid"
    add_check_constraint :client_exit_sessions, "status IN ('active', 'signed_out', 'revoked')",
                         name: "chk_client_exit_sessions_status"
  end
end

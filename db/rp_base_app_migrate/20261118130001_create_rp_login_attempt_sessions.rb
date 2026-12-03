# frozen_string_literal: true

class CreateRpLoginAttemptSessions < ActiveRecord::Migration[8.2]
  def change
    create_table(:rp_login_attempt_sessions, id: false) do |t|
      t.uuid(:rp_login_attempt_id, null: false, primary_key: true)
      t.bigint(:rp_session_id, null: false)
      t.datetime(:created_at, null: false)
    end

    add_index(
      :rp_login_attempt_sessions, :rp_session_id, unique: true,
                                                  name: "idx_rp_login_attempt_sessions_session",
    )
    add_foreign_key(
      :rp_login_attempt_sessions, :rp_login_attempts,
      column: :rp_login_attempt_id, primary_key: :id,
      name: "fk_rp_login_attempt_sessions_attempt", validate: false,
    )
    add_foreign_key(
      :rp_login_attempt_sessions, :rp_sessions,
      column: :rp_session_id, name: "fk_rp_login_attempt_sessions_session", validate: false,
    )
  end
end

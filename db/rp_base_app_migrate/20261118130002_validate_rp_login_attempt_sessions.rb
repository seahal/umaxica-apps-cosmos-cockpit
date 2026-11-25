# frozen_string_literal: true

class ValidateRpLoginAttemptSessions < ActiveRecord::Migration[8.2]
  def change
    validate_foreign_key(
      :rp_login_attempt_sessions, :rp_login_attempts,
      name: "fk_rp_login_attempt_sessions_attempt",
    )
    validate_foreign_key(
      :rp_login_attempt_sessions, :rp_sessions,
      name: "fk_rp_login_attempt_sessions_session",
    )
  end
end

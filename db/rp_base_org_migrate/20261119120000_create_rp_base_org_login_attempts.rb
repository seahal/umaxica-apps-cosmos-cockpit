# frozen_string_literal: true

class CreateRpBaseOrgLoginAttempts < ActiveRecord::Migration[8.2]
  def change
    create_table(:rp_login_attempts, id: :uuid) do |t|
      t.binary(:handle_digest, null: false)
      t.binary(:state_digest, null: false)
      t.string(:client_id, null: false, limit: 64)
      t.string(:issuer, null: false, limit: 255)
      t.string(:nonce, null: false, limit: 128)
      t.text(:verifier, null: false)
      t.string(:sender_key_version, null: false, limit: 255)
      t.string(:dpop_jkt, null: false, limit: 128)
      t.string(:return_path, null: false, limit: 2048)
      t.string(:status, null: false, limit: 16)
      t.datetime(:expires_at, null: false)
      t.timestamps(null: false)
    end

    add_check_constraint(
      :rp_login_attempts, "octet_length(handle_digest) = 32",
      name: "chk_rp_login_attempt_handle_digest",
    )
    add_check_constraint(
      :rp_login_attempts, "octet_length(state_digest) = 32",
      name: "chk_rp_login_attempt_state_digest",
    )
    add_check_constraint(
      :rp_login_attempts,
      "status IN ('pending', 'exchanging', 'completed', 'cancelled', 'expired', 'failed')",
      name: "chk_rp_login_attempt_status",
    )
    add_check_constraint(
      :rp_login_attempts, "expires_at > created_at",
      name: "chk_rp_login_attempt_expiry",
    )
    add_index(:rp_login_attempts, :state_digest, unique: true, name: "idx_rp_login_attempts_state_digest")
    add_index(:rp_login_attempts, :expires_at, name: "idx_rp_login_attempts_expiry")
    add_index(
      :rp_login_attempts, %i(handle_digest client_id), unique: true,
                                                       where: "status IN ('pending', 'exchanging')", name: "idx_rp_login_attempts_one_live_slot",
    )
  end
end

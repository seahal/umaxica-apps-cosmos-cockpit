# frozen_string_literal: true

class CreateRpBaseAppSessionStepUpEvidences < ActiveRecord::Migration[8.2]
  def change
    create_table(:rp_session_step_up_evidences) do |t|
      t.references(:rp_session, null: false, index: { unique: true })
      t.references(:rp_step_up_state, null: false, index: { unique: true })
      t.string(:acr, null: false, limit: 255)
      t.jsonb(:amr, null: false)
      t.bigint(:auth_time, null: false)
      t.string(:id_token_jti_digest, null: false, limit: 64, index: { unique: true })
      t.timestamps(null: false)

      t.check_constraint(
        "CASE WHEN jsonb_typeof(amr) = 'array' THEN jsonb_array_length(amr) > 0 ELSE false END",
        name: "chk_rp_step_up_evidence_amr",
      )
      t.check_constraint("auth_time > 0", name: "chk_rp_step_up_evidence_auth_time")
      t.check_constraint("id_token_jti_digest ~ '^[0-9a-f]{64}$'", name: "chk_rp_step_up_evidence_jti")
      t.check_constraint(
        "acr = 'https://visa.umaxica.app/acr/reauthentication'", name: "chk_rp_step_up_evidence_acr",
      )
    end
    add_foreign_key(:rp_session_step_up_evidences, :rp_sessions, on_delete: :cascade, validate: false)
    add_foreign_key(:rp_session_step_up_evidences, :rp_step_up_states, on_delete: :cascade, validate: false)
  end
end

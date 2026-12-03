# frozen_string_literal: true

class CreateRpSecretStepUpIntents < ActiveRecord::Migration[8.2]
  def change
    create_table(:rp_secret_step_up_intents) do |t|
      t.references(:rp_step_up_state, null: false, index: { unique: true }, foreign_key: { on_delete: :cascade })
      t.string(:action, null: false, limit: 12)
      t.string(:target_ref, null: false, limit: 36)
      t.check_constraint(
        "action IN ('reserve', 'present', 'confirm', 'cancel', 'reattempt', 'rename', 'revoke')",
        name: "chk_secret_step_up_intent_action",
      )
      t.check_constraint("length(target_ref) > 0", name: "chk_secret_step_up_intent_target")
    end
  end
end

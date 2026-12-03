# frozen_string_literal: true

class CreateAppAccountExperienceState < ActiveRecord::Migration[8.2]
  def change
    create_table(:app_account_experiences) do |t|
      t.references(:actor, null: false, foreign_key: { to_table: :clients }, index: { unique: true })
      t.jsonb(:explicit_values, null: false, default: {})
      t.timestamps
      t.check_constraint("jsonb_typeof(explicit_values) = 'object'", name: "account_explicit_values_object")
    end

    create_table(:app_account_notifications) do |t|
      t.references(:actor, null: false, foreign_key: { to_table: :clients }, index: { unique: true })
      t.string(:web_push_state, null: false, default: "unset")
      t.timestamps
      t.check_constraint("web_push_state IN ('unset', 'enabled', 'disabled')", name: "account_web_push_state")
    end
  end
end

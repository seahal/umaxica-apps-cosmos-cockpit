# frozen_string_literal: true

class CreateOrgAccountExperienceState < ActiveRecord::Migration[8.2]
  def change
    create_table(:org_account_experiences) do |t|
      t.references(:actor, null: false, foreign_key: { to_table: :operators }, index: { unique: true })
      t.jsonb(:explicit_values, null: false, default: {})
      t.timestamps
      t.check_constraint("jsonb_typeof(explicit_values) = 'object'", name: "account_explicit_values_object")
    end

    create_table(:org_account_notifications) do |t|
      t.references(:actor, null: false, foreign_key: { to_table: :operators }, index: { unique: true })
      t.string(:web_push_state, null: false, default: "unset")
      t.timestamps
      t.check_constraint("web_push_state IN ('unset', 'enabled', 'disabled')", name: "account_web_push_state")
    end
  end
end

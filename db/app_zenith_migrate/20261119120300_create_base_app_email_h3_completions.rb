# frozen_string_literal: true

class CreateBaseAppEmailH3Completions < ActiveRecord::Migration[8.2]
  def change
    create_table(:base_app_email_h3_completions, id: false) do |t|
      t.bigint(:client_registration_id, null: false)
      t.binary(:payload_digest, null: false)
      t.timestamptz(:accepted_at, null: false)
    end
    add_index(:base_app_email_h3_completions, :client_registration_id, unique: true)
    add_check_constraint(
      :base_app_email_h3_completions, "octet_length(payload_digest) = 32",
      name: "chk_base_app_email_h3_completion_digest",
    )
    add_foreign_key(
      :base_app_email_h3_completions, :base_app_email_h3_references,
      column: :client_registration_id, primary_key: :client_registration_id,
      on_delete: :cascade, validate: false, name: "fk_base_app_email_h3_completion_reference",
    )
  end
end

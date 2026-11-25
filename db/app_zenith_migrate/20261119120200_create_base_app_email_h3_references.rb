# frozen_string_literal: true

class CreateBaseAppEmailH3References < ActiveRecord::Migration[8.2]
  def change
    create_table(:base_app_email_h3_references, id: false) do |t|
      t.bigint(:client_registration_id, primary_key: true, null: false)
      t.binary(:reference_digest, null: false)
    end
    add_foreign_key(
      :base_app_email_h3_references, :client_registrations,
      on_delete: :cascade, validate: false, name: "fk_base_app_email_h3_registration",
    )
    add_index(:base_app_email_h3_references, :reference_digest, unique: true)
    add_check_constraint(
      :base_app_email_h3_references, "octet_length(reference_digest) = 32",
      name: "chk_base_app_email_h3_reference_digest",
    )
  end
end

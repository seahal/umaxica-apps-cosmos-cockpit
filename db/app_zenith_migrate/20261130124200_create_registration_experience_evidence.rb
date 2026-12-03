# frozen_string_literal: true

class CreateRegistrationExperienceEvidence < ActiveRecord::Migration[8.2]
  def change
    create_table(:client_registration_experience_origins) do |t|
      t.references(:registration, null: false, foreign_key: { to_table: :client_registrations, on_delete: :cascade }, index: { unique: true })
      t.binary(:experience_reference_digest, null: false)
      t.string(:host, limit: 253, null: false)
      t.check_constraint("octet_length(experience_reference_digest) = 32", name: "registration_experience_digest_size")
    end

    create_table(:app_account_experience_initializations) do |t|
      t.references(:registration_completion, null: false, foreign_key: { to_table: :client_registration_completions }, index: { unique: true })
      t.references(:actor, null: false, foreign_key: { to_table: :clients }, index: { unique: true })
      t.string(:disposition, null: false)
      t.timestamptz(:recorded_at, null: false)
      t.check_constraint("disposition IN ('applied', 'skipped')", name: "experience_initialization_disposition")
      t.check_constraint("isfinite(recorded_at)", name: "experience_initialization_finite_time")
    end
  end
end

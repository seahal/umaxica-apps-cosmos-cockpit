# frozen_string_literal: true

class CreateRpPasskeyEnrollments < ActiveRecord::Migration[8.2]
  def change
    create_table(:rp_passkey_enrollments) do |t|
      t.references(:rp_session, null: false, foreign_key: { on_delete: :cascade })
      t.string(:public_id, null: false, limit: 21, index: { unique: true })
      t.string(:client_ref, null: false, limit: 21)
      t.string(:attempt_digest, null: false, limit: 64, index: { unique: true })
      t.string(:browser_digest, null: false, limit: 64)
      t.string(:status, null: false)
      t.datetime(:expires_at, null: false)
      t.timestamps(null: false)
      t.index(%i(client_ref status expires_at))
      t.check_constraint(
        "status IN ('issued', 'admitted', 'candidate_received', 'completed', 'cancelled', 'expired', 'refused')",
        name: "chk_rp_passkey_enrollment_status",
      )
    end

    create_table(:rp_passkey_enrollment_admissions) do |t|
      t.references(
        :enrollment, null: false, index: { unique: true },
                     foreign_key: { to_table: :rp_passkey_enrollments, on_delete: :cascade },
      )
      t.string(:ceremony_digest, null: false, limit: 64)
      t.timestamps(null: false)
    end

    create_table(:rp_passkey_enrollment_candidates) do |t|
      t.references(
        :enrollment, null: false, index: { unique: true },
                     foreign_key: { to_table: :rp_passkey_enrollments, on_delete: :cascade },
      )
      t.string(:candidate_digest, null: false, limit: 64)
      t.string(:result_digest, null: false, limit: 64, index: { unique: true })
      t.jsonb(:credential, null: false)
      t.timestamps(null: false)
      t.check_constraint("jsonb_typeof(credential) = 'object'", name: "chk_rp_passkey_candidate_credential")
    end

    create_table(:rp_passkey_enrollment_transitions) do |t|
      t.references(
        :enrollment, null: false,
                     foreign_key: { to_table: :rp_passkey_enrollments, on_delete: :cascade },
      )
      t.string(:from_status, null: false)
      t.string(:to_status, null: false)
      t.string(:reason, null: false)
      t.timestamps(null: false)
    end
  end
end

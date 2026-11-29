# frozen_string_literal: true

class CreateClientFirstMethodEnrollments < ActiveRecord::Migration[8.2]
  def change
    create_table(:client_first_method_enrollments) do |t|
      t.references(:client, null: false, foreign_key: true)
      t.string(:public_id, limit: 25, null: false, index: { unique: true })
      t.string(:method_name, null: false)
      t.string(:state, null: false)
      t.string(:rp_session_ref, limit: 25, null: false)
      t.binary(:browser_digest, null: false)
      t.binary(:attempt_digest, null: false, index: { unique: true })
      t.binary(:result_digest, null: false, index: { unique: true })
      t.text(:payload, null: false)
      t.timestamptz(:expires_at, null: false, index: true)
      t.timestamps
      t.check_constraint("method_name IN ('email', 'totp')", name: "first_method_kind")
      t.check_constraint("state IN ('issued', 'admitted', 'proved', 'completed')", name: "first_method_state")
      t.check_constraint("length(public_id) = 21 AND length(rp_session_ref) = 21", name: "first_method_public_refs")
      t.check_constraint(
        "octet_length(browser_digest) = 32 AND octet_length(attempt_digest) = 32 AND octet_length(result_digest) = 32",
        name: "first_method_digests",
      )
    end
  end
end

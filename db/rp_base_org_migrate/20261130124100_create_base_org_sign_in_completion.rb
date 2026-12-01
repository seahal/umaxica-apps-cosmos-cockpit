# frozen_string_literal: true

class CreateBaseOrgSignInCompletion < ActiveRecord::Migration[8.2]
  def change
    create_table(:base_sign_in_completions) do |t|
      t.string(:public_id, limit: 21, null: false)
      t.references(:login_attempt, type: :uuid, null: false, foreign_key: { to_table: :rp_login_attempts }, index: { unique: true })
      t.string(:reservation_public_id, null: false)
      t.string(:subject_ref, null: false)
      t.binary(:browser_reference_digest, null: false)
      t.string(:state, null: false)
      t.timestamptz(:deadline_at, null: false)
      t.bigint(:revision, null: false, default: 0)
      t.timestamps
      t.index(:public_id, unique: true)
      t.index(:reservation_public_id, unique: true)
      t.index(:browser_reference_digest, unique: true)
      t.index(%i(state deadline_at))
      t.check_constraint("state IN ('review', 'selection', 'activating', 'completed', 'cancelled', 'expired')", name: "base_sign_in_state")
      t.check_constraint("octet_length(browser_reference_digest) = 32", name: "base_sign_in_browser_digest_size")
      t.check_constraint("isfinite(deadline_at)", name: "base_sign_in_finite_deadline")
      t.check_constraint("revision >= 0", name: "base_sign_in_revision")
    end

    create_table(:base_sign_in_staging) do |t|
      t.references(:completion, null: false, foreign_key: { to_table: :base_sign_in_completions }, index: { unique: true })
      t.jsonb(:review_values, null: false, default: {})
      t.jsonb(:selection, null: false, default: [])
      t.timestamps
      t.check_constraint("jsonb_typeof(review_values) = 'object'", name: "base_sign_in_review_values")
      t.check_constraint("jsonb_typeof(selection) = 'array'", name: "base_sign_in_selection")
    end

    create_table(:base_sign_in_completion_receipts) do |t|
      t.references(:completion, null: false, foreign_key: { to_table: :base_sign_in_completions }, index: { unique: true })
      t.references(:rp_session, null: false, foreign_key: true, index: { unique: true })
      t.timestamptz(:committed_at, null: false)
      t.check_constraint("isfinite(committed_at)", name: "base_sign_in_finite_commit_time")
    end
  end
end

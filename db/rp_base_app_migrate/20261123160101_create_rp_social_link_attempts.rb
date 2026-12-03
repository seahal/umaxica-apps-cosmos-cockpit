# frozen_string_literal: true

class CreateRpSocialLinkAttempts < ActiveRecord::Migration[8.2]
  STATES = "('issued', 'admitted', 'candidate_received', 'completed', 'cancelled', 'expired', 'refused')"

  def change
    create_table(:rp_social_link_attempts) do |t|
      t.string(:public_id, limit: 21, null: false, index: { unique: true })
      t.references(:rp_session, null: false, foreign_key: { on_delete: :cascade })
      t.string(:provider, null: false)
      t.string(:state, null: false)
      t.integer(:version, default: 0, null: false)
      t.binary(:browser_binding_digest, null: false)
      t.binary(:attempt_ref_digest, null: false, index: { unique: true })
      t.timestamptz(:expires_at, null: false)
      t.timestamps(null: false)
      t.index(:expires_at)
      t.check_constraint("provider IN ('google', 'apple')", name: "chk_social_link_attempt_provider")
      t.check_constraint("state IN #{STATES}", name: "chk_social_link_attempt_state")
      t.check_constraint("version >= 0", name: "chk_social_link_attempt_version")
      t.check_constraint(
        "octet_length(browser_binding_digest) = 32 AND octet_length(attempt_ref_digest) = 32",
        name: "chk_social_link_attempt_digests",
      )
    end

    create_table(:rp_social_link_candidates) do |t|
      t.references(
        :attempt, null: false, index: { unique: true },
                  foreign_key: { to_table: :rp_social_link_attempts, on_delete: :cascade },
      )
      t.string(:issuer, null: false)
      t.text(:subject, null: false)
      t.string(:audience, null: false)
      t.binary(:candidate_digest, null: false)
      t.binary(:result_ref_digest, null: false)
      t.timestamptz(:created_at, null: false)
      t.check_constraint(
        "octet_length(candidate_digest) = 32 AND octet_length(result_ref_digest) = 32",
        name: "chk_social_link_candidate_digests",
      )
    end

    create_transition_table
  end

  private

  def create_transition_table
    create_table(:rp_social_link_transitions) do |t|
      t.references(:attempt, null: false, index: false, foreign_key: { to_table: :rp_social_link_attempts, on_delete: :cascade })
      t.integer(:version, null: false)
      t.string(:from_state, null: false)
      t.string(:to_state, null: false)
      t.string(:reason, null: false)
      t.timestamptz(:occurred_at, null: false)
      t.index(%i(attempt_id version), unique: true)
      t.check_constraint("version > 0", name: "chk_social_link_transition_version")
      t.check_constraint(
        "from_state IN #{STATES} AND to_state IN #{STATES} AND from_state <> to_state",
        name: "chk_social_link_transition_states",
      )
    end
  end
end

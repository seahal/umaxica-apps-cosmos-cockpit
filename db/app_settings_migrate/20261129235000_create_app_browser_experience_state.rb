# frozen_string_literal: true

class CreateAppBrowserExperienceState < ActiveRecord::Migration[8.2]
  def change
    create_table(:app_browser_experiences) do |t|
      t.string(:host, null: false, limit: 253)
      t.binary(:reference_digest, null: false)
      t.jsonb(:explicit_values, null: false, default: {})
      t.string(:state, null: false, default: "active")
      t.timestamptz(:expires_at, null: false)
      t.timestamps
      t.index(%i(host reference_digest), unique: true)
      t.index(:expires_at)
      t.check_constraint("state IN ('active', 'invalidated')", name: "browser_record_state")
      t.check_constraint("octet_length(reference_digest) = 32", name: "browser_reference_digest_size")
      t.check_constraint("jsonb_typeof(explicit_values) = 'object'", name: "browser_explicit_values_object")
    end

    create_table(:app_browser_consents) do |t|
      t.string(:host, null: false, limit: 253)
      t.binary(:reference_digest, null: false)
      t.boolean(:consented, null: false, default: false)
      t.boolean(:functional, null: false, default: false)
      t.boolean(:performant, null: false, default: false)
      t.boolean(:targetable, null: false, default: false)
      t.string(:policy_version, null: false)
      t.timestamptz(:decided_at, null: false)
      t.string(:state, null: false, default: "active")
      t.timestamptz(:expires_at, null: false)
      t.timestamps
      t.index(%i(host reference_digest), unique: true)
      t.index(:expires_at)
      t.check_constraint("state IN ('active', 'invalidated')", name: "browser_record_state")
      t.check_constraint("octet_length(reference_digest) = 32", name: "browser_reference_digest_size")
    end

    create_table(:app_browser_affinities) do |t|
      t.string(:host, null: false, limit: 253)
      t.binary(:reference_digest, null: false)
      t.string(:last_sign_in_method, null: false)
      t.string(:state, null: false, default: "active")
      t.timestamptz(:expires_at, null: false)
      t.timestamps
      t.index(%i(host reference_digest), unique: true)
      t.index(:expires_at)
      t.check_constraint("state IN ('active', 'invalidated')", name: "browser_record_state")
      t.check_constraint("octet_length(reference_digest) = 32", name: "browser_reference_digest_size")
    end
  end
end

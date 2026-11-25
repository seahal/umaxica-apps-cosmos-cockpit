# frozen_string_literal: true

class CreateRpBaseAppOpSessionTombstones < ActiveRecord::Migration[8.2]
  def up
    create_table(:rp_op_session_tombstones, primary_key: %i(issuer realm client_id sid)) do |t|
      t.text(:issuer, null: false)
      t.text(:realm, null: false)
      t.text(:client_id, null: false)
      t.text(:sid, null: false)
      t.timestamptz(:revoked_at, null: false)
    end

    # Copy revocations into the new table within the schema transaction.
    safety_assured do
      execute(<<~SQL.squish)
        INSERT INTO rp_op_session_tombstones (issuer, realm, client_id, sid, revoked_at)
        SELECT issuer, realm, client_id, sid, revoked_at
        FROM rp_op_session_bindings
        WHERE revoked_at IS NOT NULL
      SQL
    end
  end

  def down
    drop_table(:rp_op_session_tombstones)
  end
end

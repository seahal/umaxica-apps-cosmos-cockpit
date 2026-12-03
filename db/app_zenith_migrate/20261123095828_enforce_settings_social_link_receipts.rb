# frozen_string_literal: true

class EnforceSettingsSocialLinkReceipts < ActiveRecord::Migration[8.2]
  disable_ddl_transaction!

  TABLE = :client_social_audit_outboxes
  INDEX = "idx_client_social_audit_linked_operation"

  def up
    conflicts = connection.select_values(<<~SQL.squish)
      SELECT string_agg(id::text, ',' ORDER BY id)
        FROM client_social_audit_outboxes
       WHERE event_name = 'linked'
       GROUP BY operation_ref
      HAVING COUNT(*) > 1
    SQL
    if conflicts.any?
      raise ActiveRecord::MigrationError, "Duplicate social link receipts: ids=#{conflicts.join(";")}"
    end

    index = connection.indexes(TABLE).find { |entry| entry.name == INDEX }
    return if index&.valid?

    remove_index(TABLE, name: INDEX, algorithm: :concurrently) if index
    add_index(TABLE, :operation_ref, unique: true, where: "event_name = 'linked'", name: INDEX, algorithm: :concurrently)
  end

  def down
    remove_index(TABLE, name: INDEX, algorithm: :concurrently)
  end
end

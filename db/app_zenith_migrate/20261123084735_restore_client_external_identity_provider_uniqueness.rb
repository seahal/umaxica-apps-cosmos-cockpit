# frozen_string_literal: true

class RestoreClientExternalIdentityProviderUniqueness < ActiveRecord::Migration[8.2]
  disable_ddl_transaction!

  TABLE = :client_external_identities
  INDEX = "idx_client_external_identities_client_provider"
  REPLACEMENT_INDEX = "idx_client_external_identities_provider_swap"

  def up
    replace_index!(%i(client_id provider))
  end

  def down
    reject_existing_conflicts!
    replace_index!(:client_id)
  rescue ActiveRecord::RecordNotUnique
    remove_index(TABLE, name: REPLACEMENT_INDEX, algorithm: :concurrently)
    reject_existing_conflicts!
    raise
  end

  private

  def replace_index!(columns)
    replacement = connection.indexes(TABLE).find { |index| index.name == REPLACEMENT_INDEX }
    if replacement && !replacement.valid?
      remove_index(TABLE, name: REPLACEMENT_INDEX, algorithm: :concurrently)
      replacement = nil
    end

    # Keep a valid uniqueness constraint in place throughout the concurrent swap.
    unless replacement
      add_index(
        TABLE, columns, unique: true, where: "released_at IS NULL",
                        name: REPLACEMENT_INDEX, algorithm: :concurrently,
      )
    end
    remove_index(TABLE, name: INDEX, algorithm: :concurrently, if_exists: true)
    rename_index(TABLE, REPLACEMENT_INDEX, INDEX)
  end

  def reject_existing_conflicts!
    conflicts = connection.select_values(<<~SQL.squish)
      SELECT string_agg(id::text, ',' ORDER BY id)
        FROM client_external_identities
       WHERE released_at IS NULL
       GROUP BY client_id
      HAVING COUNT(*) > 1
    SQL
    return if conflicts.empty?

    raise ActiveRecord::MigrationError,
          "client_external_identities has unresolved active binding conflicts: rows=#{conflicts.join(";")}"
  end
end

# frozen_string_literal: true

class AddUnlinkedClientExternalIdentityState < ActiveRecord::Migration[8.2]
  disable_ddl_transaction!

  TABLE = :client_external_identities
  CONSTRAINT = "chk_client_external_identities_state"
  PREVIOUS_STATES = "state IN ('active', 'consent_revoked', 'account_deleted')"
  UNLINKED_STATES = "state IN ('active', 'consent_revoked', 'account_deleted', 'unlinked')"

  def up
    replace_check!(UNLINKED_STATES)
  end

  def down
    replace_check!(PREVIOUS_STATES) do
      ids = connection.select_values(<<~SQL.squish)
        SELECT id FROM client_external_identities WHERE state = 'unlinked' ORDER BY id
      SQL
      unless ids.empty?
        raise ActiveRecord::MigrationError, "client_external_identities contains unlinked rows: ids=#{ids.join(",")}"
      end
    end
  end

  private

  def replace_check!(expression)
    # Replace the constraint atomically, then validate it without blocking writes.
    connection.transaction do
      remove_check_constraint(TABLE, name: CONSTRAINT)
      yield if block_given?
      add_check_constraint(TABLE, expression, name: CONSTRAINT, validate: false)
    end
    validate_check_constraint(TABLE, name: CONSTRAINT)
  end
end

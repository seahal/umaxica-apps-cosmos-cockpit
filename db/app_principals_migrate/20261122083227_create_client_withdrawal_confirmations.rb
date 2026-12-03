# frozen_string_literal: true

# One row per confirmed Client withdrawal. The deadlines are snapshots taken once, at confirmation,
# from the database clock; nothing later (configuration, resubmission, re-login) moves them.
class CreateClientWithdrawalConfirmations < ActiveRecord::Migration[8.2]
  def change
    create_table :client_withdrawal_confirmations do |t|
      t.references :client_withdrawal_flow, null: false, foreign_key: true, index: { unique: true }
      t.references :client, null: false, foreign_key: true
      t.string :cause, null: false
      t.datetime :confirmed_at, null: false
      t.datetime :recovery_available_at, null: false
      t.datetime :early_termination_available_at, null: false
      t.datetime :access_deadline_at, null: false
      t.timestamps
    end

    add_check_constraint :client_withdrawal_confirmations, "cause IN ('self', 'forced')",
                         name: "chk_client_withdrawal_confirmations_cause"
    add_check_constraint :client_withdrawal_confirmations,
                         "confirmed_at < recovery_available_at AND " \
                         "recovery_available_at < early_termination_available_at AND " \
                         "early_termination_available_at < access_deadline_at",
                         name: "chk_client_withdrawal_confirmations_order"
    # 31 x 24 hours of absolute time; a calendar-day interval would follow the session time zone.
    add_check_constraint :client_withdrawal_confirmations,
                         "access_deadline_at = confirmed_at + interval '744 hours'",
                         name: "chk_client_withdrawal_confirmations_deadline"
  end
end

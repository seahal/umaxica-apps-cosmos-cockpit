# frozen_string_literal: true

class AddVisaStatusDeadlineToRpBaseAppSessions < ActiveRecord::Migration[8.2]
  def change
    add_column :rp_sessions, :visa_status_valid_until, :datetime, null: false, default: Time.utc(1970)
  end
end

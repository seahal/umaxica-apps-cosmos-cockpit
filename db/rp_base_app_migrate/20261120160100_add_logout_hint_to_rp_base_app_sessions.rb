# frozen_string_literal: true

class AddLogoutHintToRpBaseAppSessions < ActiveRecord::Migration[8.2]
  def change
    add_column :rp_sessions, :logout_id_token_hint, :text, null: false, default: ""
  end
end

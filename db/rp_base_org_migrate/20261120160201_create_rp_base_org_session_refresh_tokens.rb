# frozen_string_literal: true

class CreateRpBaseOrgSessionRefreshTokens < ActiveRecord::Migration[8.2]
  def change
    create_table(:rp_session_refresh_tokens) do |t|
      t.references(
        :rp_session, null: false, index: { unique: true },
                     foreign_key: { to_table: :rp_sessions, on_delete: :cascade },
      )
      t.text(:refresh_token, null: false)
      t.timestamptz(:refresh_expires_at, null: false, precision: 6, index: true)
    end
  end
end

# frozen_string_literal: true

class RecordRpPasskeyEnrollmentBootstrap < ActiveRecord::Migration[8.2]
  def change
    # Older unfinished attempts have no authorization provenance. Require the stricter first-method check.
    add_column(:rp_passkey_enrollments, :bootstrap, :boolean, null: false, default: true)
  end
end

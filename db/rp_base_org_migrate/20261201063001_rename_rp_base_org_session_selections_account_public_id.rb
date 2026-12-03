# frozen_string_literal: true

class RenameRpBaseOrgSessionSelectionsAccountPublicId < ActiveRecord::Migration[8.2]
  def change
    # Apply in the coordinated application cutover so active processes never use a stale column.
    safety_assured do
      rename_column(:rp_base_org_session_selections, :account_public_id, :persona_public_id)
    end
  end
end

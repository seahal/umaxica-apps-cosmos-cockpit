# typed: false
# frozen_string_literal: true

class OrgBaseSignInCompletionReceipt < RpBaseOrgRecord
  self.table_name = "base_sign_in_completion_receipts"

  belongs_to :completion, class_name: "OrgBaseSignInCompletion", inverse_of: :receipt
  belongs_to :rp_session, class_name: "RpBaseOrgSession"

  validates :committed_at, presence: true

  public

  def readonly? = persisted?
end

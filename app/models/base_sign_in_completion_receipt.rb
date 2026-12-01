# typed: false
# frozen_string_literal: true

class BaseSignInCompletionReceipt < RpBaseAppRecord
  self.table_name = "base_sign_in_completion_receipts"

  belongs_to :completion, class_name: "BaseSignInCompletion", inverse_of: :receipt
  belongs_to :rp_session, class_name: "RpBaseAppSession"

  validates :committed_at, presence: true

  public

  def readonly? = persisted?
end

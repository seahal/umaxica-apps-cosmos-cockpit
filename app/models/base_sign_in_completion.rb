# typed: false
# frozen_string_literal: true

class BaseSignInCompletion < RpBaseAppRecord
  self.table_name = "base_sign_in_completions"

  include ::BaseSignInCompletionState

  belongs_to :login_attempt, class_name: "RpLoginAttempt"
  has_one :staging, class_name: "BaseSignInStaging", foreign_key: :completion_id, inverse_of: :completion,
                    dependent: :restrict_with_error
  has_one :receipt, class_name: "BaseSignInCompletionReceipt", foreign_key: :completion_id, inverse_of: :completion,
                    dependent: :restrict_with_error

  validates :public_id, presence: true, length: { is: 21 }
  validates :browser_reference_digest, presence: true, length: { is: 32 }
  validates :reservation_public_id, :subject_ref, :deadline_at, presence: true
  validates :state, inclusion: { in: BaseSignInCompletionState::STATES }
  validates :revision, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end

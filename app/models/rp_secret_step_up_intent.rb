# frozen_string_literal: true

class RpSecretStepUpIntent < RpBaseAppRecord
  belongs_to :rp_step_up_state

  attr_readonly :rp_step_up_state_id, :action, :target_ref

  validates :action, inclusion: { in: SecretManagementIntentValue::ACTIONS }
  validates :target_ref, presence: true, length: { maximum: 36 }
end

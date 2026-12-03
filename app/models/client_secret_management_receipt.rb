# frozen_string_literal: true

class ClientSecretManagementReceipt < AppZenithRecord
  belongs_to :client

  attr_readonly :intent_ref, :client_id, :action, :target_ref, :committed_at

  validates :intent_ref, presence: true, length: { is: 21 }
  validates :action, inclusion: { in: SecretManagementIntentValue::ACTIONS }
  validates :target_ref, presence: true, length: { maximum: 36 }
  validates :committed_at, presence: true
end

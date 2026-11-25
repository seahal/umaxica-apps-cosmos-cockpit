# frozen_string_literal: true

class RpBaseOrgSessionStepUpEvidence < RpBaseOrgRecord
  self.table_name = "rp_session_step_up_evidences"

  belongs_to :rp_session, class_name: "RpBaseOrgSession"
  belongs_to :rp_step_up_state, class_name: "RpBaseOrgStepUpState"

  validates :acr, :amr, :auth_time, :id_token_jti_digest, presence: true
end

# frozen_string_literal: true

class RpBaseOrgSessionRefreshToken < RpBaseOrgRecord
  self.table_name = "rp_session_refresh_tokens"

  belongs_to :rp_session, class_name: "RpBaseOrgSession", inverse_of: false
  encrypts :refresh_token

  validates :refresh_token, :refresh_expires_at, presence: true
end

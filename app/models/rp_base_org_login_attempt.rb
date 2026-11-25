# typed: false
# frozen_string_literal: true

class RpBaseOrgLoginAttempt < RpBaseOrgRecord
  include RpLoginAttemptPersistence

  self.table_name = "rp_login_attempts"
  configure_login_attempt_persistence

  REALM = RpBaseOrgOpSessionBinding::REALM
  CLIENT_ID = RpBaseOrgOpSessionBinding::CLIENT_ID
end

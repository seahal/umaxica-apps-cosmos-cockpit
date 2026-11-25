# typed: false
# frozen_string_literal: true

class RpLoginAttempt < RpBaseAppRecord
  include RpLoginAttemptPersistence

  self.table_name = "rp_login_attempts"
  configure_login_attempt_persistence

  REALM = RpBaseAppOpSessionBinding::REALM
  CLIENT_ID = RpBaseAppOpSessionBinding::CLIENT_ID

  has_one :rp_login_attempt_session, dependent: :restrict_with_error, inverse_of: :rp_login_attempt
end

# typed: false
# frozen_string_literal: true

# Immutable association proving which RP session a successfully completed attempt installed.
class RpLoginAttemptSession < RpBaseAppRecord
  belongs_to :rp_login_attempt, inverse_of: :rp_login_attempt_session
  belongs_to :rp_session, class_name: "RpBaseAppSession", inverse_of: :rp_login_attempt_session

  validates :rp_login_attempt_id, :rp_session_id, uniqueness: true

  public

  def readonly? = persisted?
end

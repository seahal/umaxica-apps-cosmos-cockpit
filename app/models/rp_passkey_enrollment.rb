# frozen_string_literal: true

class RpPasskeyEnrollment < RpBaseAppRecord
  LIFETIME = 10.minutes
  UNFINISHED_STATUSES = %w(issued admitted candidate_received).freeze
  TERMINAL_REFUSALS = %w(cancelled expired refused).freeze
  TRANSITIONS = {
    "issued" => (%w(admitted) + TERMINAL_REFUSALS).freeze,
    "admitted" => (%w(candidate_received) + TERMINAL_REFUSALS).freeze,
    "candidate_received" => (%w(completed) + TERMINAL_REFUSALS).freeze,
  }.freeze

  belongs_to :rp_session, class_name: "RpBaseAppSession"

  has_one :admission, class_name: "RpPasskeyEnrollmentAdmission", foreign_key: :enrollment_id,
                      inverse_of: :enrollment, dependent: :delete
  has_one :candidate, class_name: "RpPasskeyEnrollmentCandidate", foreign_key: :enrollment_id,
                      inverse_of: :enrollment, dependent: :delete
  has_many :transitions, class_name: "RpPasskeyEnrollmentTransition", foreign_key: :enrollment_id,
                         inverse_of: :enrollment, dependent: :delete_all

  validates :public_id, :client_ref, length: { is: PublicId::GENERATION_SIZE }
  validates :attempt_digest, :browser_digest, format: { with: /\A[0-9a-f]{64}\z/ }
  validates :expires_at, presence: true

  scope :unfinished_at, ->(time) { where(status: UNFINISHED_STATUSES).where("expires_at > ?", time) }

  public

  def transition!(to:, reason:)
    with_lock do
      from = status
      unless TRANSITIONS.fetch(from, []).include?(to)
        raise ArgumentError, "Invalid passkey enrollment transition"
      end

      update!(status: to)
      transitions.create!(from_status: from, to_status: to, reason:)
    end
  end
end

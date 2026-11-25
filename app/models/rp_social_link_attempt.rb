# frozen_string_literal: true

class RpSocialLinkAttempt < RpBaseAppRecord
  LIFETIME = 10.minutes
  TERMINAL_REFUSALS = %w(cancelled expired refused).freeze
  TRANSITIONS = {
    "issued" => (["admitted"] + TERMINAL_REFUSALS).freeze,
    "admitted" => (["candidate_received"] + TERMINAL_REFUSALS).freeze,
    "candidate_received" => (["completed"] + TERMINAL_REFUSALS).freeze,
  }.freeze
  STATES = (TRANSITIONS.keys + ["completed"] + TERMINAL_REFUSALS).freeze

  belongs_to :rp_session, class_name: "RpBaseAppSession"
  has_one :candidate, class_name: "RpSocialLinkCandidate", foreign_key: :attempt_id,
                      inverse_of: :attempt, dependent: :delete
  has_many :transitions, class_name: "RpSocialLinkTransition", foreign_key: :attempt_id,
                         inverse_of: :attempt, dependent: :delete_all

  attr_readonly :public_id, :rp_session_id, :provider, :browser_binding_digest, :attempt_ref_digest, :expires_at

  validates :public_id, length: { is: PublicId::GENERATION_SIZE }
  validates :provider, inclusion: { in: ClientExternalIdentity::PROVIDERS }
  validates :state, inclusion: { in: STATES }
  validates :version, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :browser_binding_digest, :attempt_ref_digest, length: { is: 32 }
  validates :expires_at, presence: true

  public

  def transition!(to:, expected_version:, reason:)
    with_lock do
      now = self.class.database_now
      if expires_at <= now && to != "expired"
        raise ArgumentError, "Expired social link attempt"
      end

      record_transition!(to:, expected_version:, reason:, now:)
    end
  end

  def complete_from_receipt!(expected_version:, receipt:)
    unless receipt.is_a?(ClientSocialAuditOutbox) && receipt.persisted? &&
        receipt.event_name == "linked" && receipt.operation_ref == public_id && receipt.provider == provider
      raise ArgumentError, "A committed receipt is required to complete social link"
    end

    with_lock do
      record_transition!(
        to: "completed", expected_version:, reason: "binding_committed", now: self.class.database_now,
      )
    end
  end

  private

  def record_transition!(to:, expected_version:, reason:, now:)
    from = state
    unless version == expected_version && TRANSITIONS.fetch(from, []).include?(to)
      raise ArgumentError, "Invalid social link transition"
    end

    update!(state: to, version: version + 1)
    transitions.create!(from_state: from, to_state: to, version: version, reason:, occurred_at: now)
  end
end

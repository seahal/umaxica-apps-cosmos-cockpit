# frozen_string_literal: true

class ClientWithdrawalExport < AppPrincipalRecord
  class InvalidTransition < StandardError; end

  OPEN_STATUSES = %w(requested generating ready).freeze
  TRANSITIONS = {
    "requested" => %w(generating withdrawn).freeze,
    "generating" => %w(ready failed withdrawn).freeze,
    "ready" => %w(withdrawn).freeze,
    "failed" => [].freeze,
    "withdrawn" => [].freeze,
  }.freeze

  belongs_to :client
  belongs_to :client_withdrawal_confirmation
  has_one :client_withdrawal_export_file, inverse_of: :client_withdrawal_export, dependent: :restrict_with_error
  attr_readonly :public_id, :client_id, :client_withdrawal_confirmation_id, :requested_at

  validates :status, inclusion: { in: TRANSITIONS.keys }

  public

  # All callers acquire the Client lock before reading or transitioning an export.
  def transition_locked!(to:, now:)
    raise InvalidTransition, "Invalid withdrawal export transition" unless TRANSITIONS.fetch(status).include?(to)

    update!(status: to, status_changed_at: now)
  end
end

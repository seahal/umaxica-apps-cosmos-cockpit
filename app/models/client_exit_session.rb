# frozen_string_literal: true

class ClientExitSession < AppPrincipalRecord
  class Unavailable < StandardError; end

  LIFETIME_SECONDS = 30 * 60
  TOKEN_FORMAT = /\A[A-Za-z0-9_-]{43}\z/
  STATUSES = %w(active signed_out revoked).freeze

  belongs_to :client
  belongs_to :client_withdrawal_confirmation
  attr_readonly :public_id, :client_id, :client_withdrawal_confirmation_id, :token_digest, :expires_at

  self.filter_attributes += [:token_digest]

  validates :public_id, presence: true, length: { is: PublicId::GENERATION_SIZE }
  validates :status, inclusion: { in: STATUSES }

  class << self
    public

    def authenticate(token:)
      return unless token.is_a?(String) && TOKEN_FORMAT.match?(token)

      AppZenithRecord.connected_to(role: :writing) do
        session = find_by(token_digest: Digest::SHA256.digest(token))
        session&.with_authorization { session }
      end
    rescue Unavailable
      nil
    end

    # Called while the owning Client is locked.
    def revoke_for_confirmation!(confirmation:, now:)
      where(client_withdrawal_confirmation_id: confirmation.id, client_id: confirmation.client_id, status: "active")
        .find_each { |session| session.update!(status: "revoked", status_changed_at: now) }
    end
  end

  public

  def with_authorization
    AppZenithRecord.connected_to(role: :writing) do
      Client.transaction do
        owner = Client.lock.find(client_id)
        now = Client.database_now
        yield authorize_locked!(client: owner, now: now), now
      end
    end
  end

  def authorize_locked!(client:, now:)
    reload(lock: true)
    unless status == "active" && now < expires_at && client.id == client_id
      raise Unavailable, "Exit session is unavailable"
    end

    confirmation = ClientWithdrawalConfirmation.find(client_withdrawal_confirmation_id)
    policy = ClientExitPolicy.new(confirmation: confirmation, client: client, now: now)
    raise Unavailable, "Exit session is unavailable" unless policy.status?

    policy
  end

  def sign_out!
    with_authorization do |_policy, now|
      update!(status: "signed_out", status_changed_at: now)
    end
  end
end

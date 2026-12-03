# frozen_string_literal: true

class ExitSessionIssuer
  Result = Data.define(:session, :token)

  class << self
    public

    # The block must validate and consume the Access proof for this confirmation in the same DB
    # transaction, returning true only for the first successful consumption.
    def call(confirmation:)
      raise ArgumentError, "An exit proof consumer is required" unless block_given?

      AppZenithRecord.connected_to(role: :writing) do
        Client.transaction do
          client = Client.lock.find(confirmation.client_id)
          confirmation.reload
          now = Client.database_now
          policy = ClientExitPolicy.new(confirmation: confirmation, client: client, now: now)
          unless policy.login? && yield(confirmation, now) == true
            raise ClientExitSession::Unavailable, "Exit session is unavailable"
          end

          now = Client.database_now
          unless confirmation.exit_available?(now: now)
            raise ClientExitSession::Unavailable, "Exit session is unavailable"
          end

          token = SecureRandom.urlsafe_base64(32)
          session = ClientExitSession.create!(
            client: client, client_withdrawal_confirmation: confirmation,
            public_id: PublicId.generate, token_digest: Digest::SHA256.digest(token), status: "active",
            expires_at: [confirmation.access_deadline_at, now + ClientExitSession::LIFETIME_SECONDS].min,
            status_changed_at: now,
          )
          Result.new(session: session, token: token)
        end
      end
    end
  end
end

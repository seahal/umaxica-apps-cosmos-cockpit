# frozen_string_literal: true

class ClientWithdrawalChecklistQuery
  class << self
    public

    def call(client:)
      ActiveRecord::Base.connected_to_many(AppZenithRecord, AvatarRecord, role: :writing) do
        {
          active_avatars: BaseSwitcherAuthority.new(surface: :app, principal: client).available_avatars.empty?,
          pending_transfers: !pending_transfer?(client),
        }
      end
    end

    private

    def pending_transfer?(client)
      now = Avatar.database_now
      personas = ClientPersona.joins(:client_identity)
        .where(client_identities: { source_record_id: client.id }).pluck(:public_id)
      return true if AvatarOwnershipTransfer.pending.where(
        request_actor_surface: "app", request_actor_public_id: personas,
      ).where("expires_at > ?", now).exists?

      reservations = AvatarTransferReservation.pending.where("expires_at > ?", now)
      reservations.joins(:enterprise_to_enterprise_detail)
        .where(avatar_enterprise_to_enterprise_transfer_details: { request_actor_public_id: client.public_id }).exists? ||
        reservations.joins(:enterprise_to_bureau_detail)
          .where(avatar_enterprise_to_bureau_transfer_details: { request_actor_public_id: client.public_id }).exists?
    end
  end
end

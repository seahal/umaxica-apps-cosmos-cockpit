# frozen_string_literal: true

class ClientWithdrawalRpRevocation
  class << self
    public

    # The caller holds the Client lock, the same lock used by the RP login finalizer.
    def call(client:)
      RpBaseAppRecord.connected_to(role: :writing) do
        bindings = RpBaseAppOpSessionBinding.where(
          identity_binding_id: RpBaseAppIdentityBinding.where(subject: client.public_id).select(:id),
        )
        bindings.where(id: RpBaseAppSession.where(revoked_at: nil).select(:op_session_binding_id))
          .find_each { |binding| RpCellSessionRevoker.record_inactive!(binding) }
      end
    end
  end
end

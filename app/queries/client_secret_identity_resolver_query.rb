# frozen_string_literal: true

class ClientSecretIdentityResolverQuery
  def self.call(identifier:, client: nil, at: Client.database_now)
    email_digest = IdentifierBlindIndex.bidx_for_email(identifier, realm: :app)
    telephone_digest = IdentifierBlindIndex.bidx_for_telephone(identifier, realm: :app)
    contacts = []
    if email_digest
      scope = ClientEmail.effective_binding.where(
        address_digest: email_digest, user_email_status_id: ClientEmailStatus::VERIFIED,
      )
      contacts << (client ? scope.lock.find_by(user_id: client.id) : scope.first)
    end
    if telephone_digest
      scope = ClientTelephone.effective_binding.where(
        number_digest: telephone_digest, user_identity_telephone_status_id: ClientTelephoneStatus::VERIFIED,
      )
      contacts << (client ? scope.lock.find_by(user_id: client.id) : scope.first)
    end
    owners = contacts.compact.select { |contact| contact.accessible?(at) }.map(&:user_id).uniq
    Client.find_by(id: owners.first) if owners.one?
  rescue ArgumentError, EncodingError
    nil
  end
end

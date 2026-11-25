# typed: false
# frozen_string_literal: true

# Creates the account rows of a completing registration inside the caller's app_zenith transaction:
# the ACTIVE Client (owner item O-5), the effective contact binding, the registered passkey when the
# method requires one, and the ClientRegistrationCompletion receipt. The caller then completes the
# registration through ClientRegistrationTransitionWriter in the same transaction.
class ClientRegistrationAccountCreator
  INITIAL_AUTHENTICATION_EPOCH = 0

  Credential = Data.define(:credential_id, :public_key, :sign_count, :backup_eligible, :backed_up, :signed_record)

  class << self
    public

    def call!(registration:, credential:, social_proof: nil)
      raise ArgumentError, "account creation requires the app_zenith transaction" unless
        ClientRegistration.lease_connection.transaction_open?

      if ClientRegistrationSocialProof::PROFILES.key?(registration.method_key)
        unless credential.nil? && social_proof.is_a?(ClientRegistrationSocialProof) &&
            social_proof.provider == registration.method_key && social_proof.subject == registration.identifier
          raise ArgumentError, "social registration requires its verified subject"
        end
      else
        validate_credential!(registration, credential)
      end

      now = Client.database_now
      client = Client.create!(
        public_id: registration.public_id,
        status_id: ClientStatus::ACTIVE, security_mode_id: SecurityModeConfigurable::NORMAL,
        visibility_id: ClientVisibility::USER, birthdate: registration.birthdate,
        webauthn_user_handle: registration.webauthn_user_handle, authentication_epoch: INITIAL_AUTHENTICATION_EPOCH,
      )
      if ClientRegistrationSocialProof::PROFILES.key?(registration.method_key)
        create_social_identity!(client, social_proof)
      else
        contact = create_contact!(registration:, client:, now:)
        ClientContactAuditOutbox.record!(
          contact_kind: registration.method_key, event_name: "finalized", owner_ref: client.public_id,
          contact_ref: contact.public_id, operation_ref: registration.public_id, actor_ref: client.public_id,
        )
        create_passkey!(registration:, client:, credential:) if registration.credential_required?
      end
      ClientRegistrationCompletion.create!(
        public_id: PublicId.generate, client:, sign_up_flow_ref: registration.public_id,
        method_id: registration.method_id, completed_at: now,
      )

    end

    private

    def create_social_identity!(client, proof)
      identity = ClientExternalIdentity.create!(
        client:, provider: proof.provider, issuer: proof.issuer,
        subject: proof.subject, audience: proof.audience, verification_authority: "access_#{proof.provider}_oidc",
        verified_at: proof.verified_at,
      )
      ClientSocialAuditOutbox.record!(identity:, owner: client, event_name: "linked")
    end

    def create_contact!(registration:, client:, now:)
      case registration.method_key
      when "email"
        ClientEmail.create!(
          user: client, address: registration.identifier, user_email_status_id: ClientEmailStatus::VERIFIED,
          binding_finalized_at: now,
        )
      when "telephone"
        ClientTelephone.create!(
          user: client, number: registration.identifier,
          user_identity_telephone_status_id: ClientTelephoneStatus::VERIFIED, binding_finalized_at: now,
        )
      else
        raise ArgumentError, "unsupported registration method #{registration.method_key.inspect}"
      end
    end

    def validate_credential!(registration, credential)
      if registration.credential_required?
        raise ArgumentError, "registration requires one passkey" unless credential.is_a?(Credential)
      elsif credential
        raise ArgumentError, "registration does not accept a passkey"
      end
    end

    def create_passkey!(registration:, client:, credential:)
      PasskeyRegistrationOperation.call!(
        actor: client, passkey_class: ClientPasskey, signed_record: credential.signed_record.presence,
        attributes: {
          webauthn_id: credential.credential_id,
          public_key: credential.public_key,
          sign_count: credential.sign_count,
          backup_eligibility: credential.backup_eligible ? "eligible" : "ineligible",
          backup_observation: credential.backed_up ? "backed_up" : "not_backed_up",
        },
        audit: {
          event_type: "passkey.registered.signup", surface: "app", operation_ref: registration.public_id,
        },
      )
    end
  end
end

# frozen_string_literal: true

class ClientSecretNameCommitter
  class Denied < StandardError; end

  class InvalidName < ArgumentError; end

  TransactionConflict = ClientSecretManagementCommitOperation::TransactionConflict

  class DependencyFailure < StandardError; end

  class << self
    public

    def call!(actor_context:, token:, credential:, name:, step_up_evidence:, browser_nonce:)
      unless name.is_a?(String) && name.valid_encoding? && name.exclude?("\0") &&
          name.present? && name.length <= 255
        raise InvalidName, "Secret name must be a nonempty string of at most 255 characters"
      end
      raise Denied unless credential.is_a?(ClientSecretCredential) && credential.persisted?

      actor = actor_context.subject
      intent = SecretManagementIntentValue.new(action: "rename", target_ref: credential.public_id)
      ClientSecretManagementCommitOperation.call(
        actor:, session: token, evidence: step_up_evidence, browser_nonce:, intent:,
      ) do |now|
        owned = actor.client_secret_credentials.lock.find_by(id: credential.id, public_id: intent.target_ref)
        unless owned&.available_at?(at: now) &&
            ClientSecretCredentialPolicy.new(owned, user: actor).apply(:update?)
          raise Denied
        end

        owned.update!(name:)
        ClientSecretAuditOutbox.record!(
          actor_context:, client_ref: actor.public_id, credential_ref: owned.public_id,
          operation_ref: SecureRandom.uuid, occurred_at: now, event_name: "secret.renamed",
        )
        owned
      end
    rescue ClientSecretManagementCommitOperation::Denied
      raise Denied
    rescue ActiveRecord::StatementInvalid, ActiveRecord::ConnectionNotEstablished
      raise DependencyFailure, "Secret name storage is unavailable"
    end
  end
end

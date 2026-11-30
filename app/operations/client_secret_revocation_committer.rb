# frozen_string_literal: true

class ClientSecretRevocationCommitter
  class Denied < StandardError; end

  class DependencyFailure < StandardError; end

  class << self
    public

    def call!(actor_context:, token:, credential:, purge_after:, step_up_evidence:, browser_nonce:)
      unless purge_after.is_a?(ActiveSupport::Duration) && purge_after.value.finite? && purge_after.value.positive?
        raise ArgumentError, "Secret retirement requires a positive finite retention duration"
      end
      raise Denied unless credential.is_a?(ClientSecretCredential) && credential.persisted?

      actor = actor_context.subject
      intent = SecretManagementIntentValue.new(action: "revoke", target_ref: credential.public_id)
      ClientSecretManagementCommitOperation.call(
        actor:, session: token, evidence: step_up_evidence, browser_nonce:, intent:,
      ) do |now|
        owned = actor.client_secret_credentials.lock.find_by(id: credential.id, public_id: intent.target_ref)
        raise Denied unless owned && ClientSecretCredentialPolicy.new(owned, user: actor).apply(:destroy?)

        owned.commit_management_revocation!(actor_context:, at: now, purge_at: (now + purge_after).round(6))
      end
    rescue ClientSecretCredential::InvalidTransition, ClientSecretManagementCommitOperation::Denied
      raise Denied
    rescue ActiveRecord::StatementInvalid, ActiveRecord::ConnectionNotEstablished
      raise DependencyFailure, "Secret revocation storage is unavailable"
    end
  end
end

# frozen_string_literal: true

class ClientSecretStorageConfirmationCommitter
  class Denied < StandardError; end

  class InvalidState < Denied; end

  class DependencyFailure < StandardError; end

  TransactionConflict = ClientSecretManagementCommitOperation::TransactionConflict

  class << self
    public

    def call!(actor_context:, token:, issuance:, step_up_evidence:, browser_nonce:)
      actor = actor_context.subject
      intent = SecretManagementIntentValue.new(action: "confirm", target_ref: issuance.public_id)
      ClientSecretManagementCommitOperation.call(
        actor:, session: token, evidence: step_up_evidence, browser_nonce:, intent:,
      ) do |now|
        owned = ClientSecretIssuance.lock.find_by(id: issuance.id, public_id: intent.target_ref, client: actor)
        unless owned && owned.origin == "manual" && owned.sign_up_flow_ref.nil? &&
            token.continues_secret_issuance?(
              issuance_ref: owned.public_id,
              browser_session_ref: owned.browser_session_ref,
            )
          raise Denied
        end

        confirm!(actor_context, owned, now)
      end
    rescue ClientSecretManagementCommitOperation::Denied
      raise Denied
    rescue ActiveRecord::StatementInvalid, ActiveRecord::ConnectionNotEstablished
      raise DependencyFailure, "Secret confirmation storage is unavailable"
    end

    private

    def confirm!(context, owned, now)
      actor = context.subject
      raise Denied unless owned.state(at: now) == :pending_confirmation && owned.planned_count == 1

      candidates = owned.credentials.where(client: actor).lock.limit(2).to_a
      candidate = candidates.first
      unless candidates.one? && candidate.confirmed_at.nil? && candidate.claimed_at.nil? &&
          candidate.revoked_at.nil? && candidate.claim_operation_id.nil? && candidate.accessible?(now) &&
          ClientSecretAuditOutbox.exists?(
            event_name: "secret.presented", client_ref: actor.public_id, credential_ref: candidate.public_id,
            operation_ref: owned.origin_operation_id, occurred_at: owned.presented_at,
          )
        raise InvalidState
      end

      ClientSecretCapacityQuery.call(client: actor, at: now)
      ClientSecretAuditOutbox.record!(
        actor_context: context, client_ref: actor.public_id, operation_ref: owned.origin_operation_id,
        occurred_at: now, event_name: "secret.storage_declared", item_count: 1,
      )
      owned.update!(confirmed_at: now, encrypted_payload: nil)
      ClientSecretAuditOutbox.record!(
        actor_context: context, client_ref: actor.public_id, credential_ref: candidate.public_id,
        operation_ref: owned.origin_operation_id, occurred_at: now, event_name: "secret.created",
      )
      candidate.commit_storage_confirmation!(actor_context: context, at: now)
      ClientSecretCapacityQuery.call(client: actor, at: now)
      owned
    end
  end
end

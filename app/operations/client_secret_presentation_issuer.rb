# frozen_string_literal: true

class ClientSecretPresentationIssuer
  class Denied < StandardError; end

  class AlreadyPresented < Denied; end

  class PayloadUnavailable < Denied; end

  class << self
    public

    def call!(actor_context:, token:, issuance:, step_up_evidence:, browser_nonce:)
      actor = actor_context.subject
      intent = SecretManagementIntentValue.new(action: "present", target_ref: issuance.public_id)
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
        raise AlreadyPresented if owned.presented_at
        unless owned.state(at: now) == :pending_presentation && owned.planned_count == 1 &&
            owned.encrypted_payload.nil? && !owned.credentials.exists?
          raise PayloadUnavailable
        end

        # Generate only inside the protected disclosure transaction. Never persist plaintext
        # or a resumable payload for this one-shot manual delivery.
        raw = SecureRandom.base58(32)
        candidate = owned.credentials.create!(client: actor, name: "Secret", password: raw)
        ClientSecretAuditOutbox.record!(
          actor_context:, client_ref: actor.public_id, credential_ref: candidate.public_id,
          operation_ref: owned.origin_operation_id, occurred_at: now, event_name: "secret.presented", item_count: 1,
        )
        owned.update!(presented_at: now)
        [raw]
      end
    rescue ClientSecretManagementCommitOperation::AlreadyCommitted
      raise AlreadyPresented
    rescue ClientSecretManagementCommitOperation::Denied
      raise Denied
    end
  end
end

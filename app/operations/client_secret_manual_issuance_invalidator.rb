# frozen_string_literal: true

class ClientSecretManualIssuanceInvalidator
  class Denied < StandardError; end

  class << self
    public

    def call!(actor_context:, token:, issuance:, purge_after:, step_up_evidence:, browser_nonce:)
      unless purge_after.is_a?(ActiveSupport::Duration) && purge_after.value.finite? && purge_after.value.positive?
        raise ArgumentError, "Secret cancellation requires a positive finite retention duration"
      end

      actor = actor_context.subject
      intent = SecretManagementIntentValue.new(action: "cancel", target_ref: issuance.public_id)
      ClientSecretManagementCommitOperation.call(
        actor:, session: token, evidence: step_up_evidence, browser_nonce:, intent:,
      ) do |now|
        owned = ClientSecretIssuance.lock.find_by(id: issuance.id, public_id: intent.target_ref, client: actor)
        unless owned && owned.origin == "manual" && owned.sign_up_flow_ref.nil? &&
            owned.state(at: now).in?(%i(pending_presentation pending_confirmation)) &&
            token.continues_secret_issuance?(
              issuance_ref: owned.public_id,
              browser_session_ref: owned.browser_session_ref,
            )
          raise Denied
        end

        cancel!(actor_context, owned, now, (now + purge_after).round(6))
      end
    rescue ClientSecretManagementCommitOperation::Denied
      raise Denied
    end

    private

    def cancel!(context, owned, now, purge_at)
      raise Denied unless purge_at > now

      ClientSecretAuditOutbox.record!(
        actor_context: context, client_ref: context.subject.public_id, operation_ref: owned.origin_operation_id,
        occurred_at: now, event_name: "secret.issuance_canceled",
        reason: "flow_canceled", item_count: owned.planned_count,
      )
      owned.credentials.where(client: context.subject).lock.each do |candidate|
        raise Denied if candidate.confirmed_at || candidate.claimed_at || candidate.revoked_at

        candidate.update!(discard_at: now, purge_eligible_at: purge_at)
        ClientSecretAuditOutbox.record!(
          actor_context: context, client_ref: context.subject.public_id, credential_ref: candidate.public_id,
          operation_ref: owned.origin_operation_id, occurred_at: now,
          event_name: "secret.discarded", reason: "flow_canceled",
        )
      end
      owned.update!(canceled_at: now, encrypted_payload: nil, discard_at: now, purge_eligible_at: purge_at)
      owned
    end
  end
end

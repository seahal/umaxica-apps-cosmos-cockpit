# frozen_string_literal: true

# Reserves capacity without generating or disclosing a credential.
class ClientSecretManualReservationIssuer
  class Denied < StandardError; end

  class CapacityFull < StandardError; end

  class << self
    public

    def call!(actor_context:, token:, operation_id:, expires_after:, step_up_evidence:, browser_nonce:)
      unless expires_after.is_a?(ActiveSupport::Duration) && expires_after.value.finite? &&
          expires_after.value.positive?
        raise ArgumentError, "Secret reservation requires a positive finite duration"
      end

      actor = actor_context.subject
      intent = SecretManagementIntentValue.new(action: "reserve", target_ref: operation_id)
      ClientSecretManagementCommitOperation.call(
        actor:, session: token, evidence: step_up_evidence, browser_nonce:, intent:,
      ) do |now|
        reserve!(actor_context, token, intent.target_ref, now, expires_after, step_up_evidence)
      end
    rescue ClientSecretManagementCommitOperation::Denied
      raise Denied
    end

    private

    def reserve!(context, token, operation_id, now, duration, evidence)
      actor = context.subject
      unless ClientSecretCredentialPolicy.new(ClientSecretCredential, user: actor).apply(:create?) &&
          !ClientSecretAuditOutbox.exists?(operation_ref: operation_id, event_name: "secret.issuance_purged") &&
          !ClientSecretIssuance.exists?(origin_operation_id: operation_id)
        raise Denied
      end

      capacity = ClientSecretCapacityQuery.call(client: actor, at: now)
      raise CapacityFull if capacity.manual_count.zero?

      deadline = [now + duration, Time.at(evidence.auth_time + StepUpEvidenceValue::MAX_AGE_SECONDS).utc].min.round(6)
      raise Denied unless deadline > now

      issuance = ClientSecretIssuance.create!(
        client: actor, origin_operation_id: operation_id, origin: "manual", attempt_number: 1,
        browser_session_ref: token.public_id, planned_count: 1, expires_at: deadline,
        created_at: now, updated_at: now,
      )
      ClientSecretCapacityQuery.call(client: actor, at: now)
      ClientSecretAuditOutbox.record!(
        actor_context: context, client_ref: actor.public_id, operation_ref: operation_id,
        occurred_at: now, event_name: "secret.issuance_started", reason: "manual", item_count: 1,
      )
      issuance
    end
  end
end

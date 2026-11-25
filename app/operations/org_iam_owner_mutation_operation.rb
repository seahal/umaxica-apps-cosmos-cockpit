# frozen_string_literal: true

# Owner-side IAM boundary. The caller must already have authenticated the registered Base ORG
# client and verified the actor's access-token event before invoking the audited commit path.
class OrgIamOwnerMutationOperation
  GRANT_DURATIONS = [7, 30, 90, 180].freeze

  class << self
    public

    def grant(actor:, subject:, token:, evidence:, operation_id:, capability:, duration_days:, reason_code:,
              ticket_id:, request:)
      raise ArgumentError, "unsupported grant duration" unless GRANT_DURATIONS.include?(duration_days)
      raise ArgumentError, "unsupported capability" unless OperatorCapabilityGrant::CAPABILITIES.include?(capability)
      raise ArgumentError, "unsupported grant reason" unless
        OperatorCapabilityGrant::DELEGATED_GRANT_REASON_CODES.include?(reason_code)
      unless ticket_id.nil? || (ticket_id.is_a?(String) && OperatorCapabilityGrant::TICKET_ID_FORMAT.match?(ticket_id))
        raise ArgumentError, "invalid ticket"
      end

      digest = OrgIamRequestDigest.grant(
        actor_public_id: actor.public_id, subject_public_id: subject.public_id, capability:,
        duration_seconds: duration_days.days.to_i, reason_code:, ticket_id:,
      )
      authorize =
        lambda do |locked_actor|
          target = Operator.find(subject.id)
          candidate = OperatorCapabilityGrant.new(operator: target, capability:)
          target.capability_eligible? && OperatorCapabilityGrantPolicy.new(
            candidate,
            user: locked_actor,
          ).apply(:create?)
        end
      OrgIamAuditedCommitter.call(
        actor:, subject:, token:, evidence:, operation_id:, operation_kind: "grant", request_digest: digest,
        reason_code:, metadata: { capability:, ticket_id:, subject_public_id: subject.public_id },
        request_id: request.request_id, ip_address: request.remote_ip, user_agent: request.user_agent, authorize:,
      ) do |locked_actor|
        issued = OperatorCapabilityGrant.issue!(
          operator: Operator.find(subject.id), granted_by: locked_actor, capability:, reason_code:, ticket_id:,
          duration: duration_days.days,
        )
        { "grant_public_id" => issued.public_id, "expires_at" => issued.expires_at.iso8601 }
      end
    end

    def revoke(actor:, token:, evidence:, operation_id:, grant:, reason_code:, request:)
      raise ArgumentError, "unsupported revoke reason" unless OperatorCapabilityGrant::REVOKE_REASON_CODES.include?(reason_code)

      subject = Operator.find(grant.operator_id)
      digest = OrgIamRequestDigest.revoke(
        actor_public_id: actor.public_id, subject_public_id: subject.public_id,
        grant_public_id: grant.public_id, reason_code:,
      )
      authorize =
        ->(locked_actor) do
          OperatorCapabilityGrantPolicy.new(grant, user: locked_actor).apply(:submit_revocation?)
        end
      OrgIamAuditedCommitter.call(
        actor:, subject:, token:, evidence:, operation_id:, operation_kind: "revoke", request_digest: digest,
        reason_code:, metadata: { capability: grant.capability,
                                  grant_public_id: grant.public_id,
                                  subject_public_id: subject.public_id, },
        request_id: request.request_id, ip_address: request.remote_ip, user_agent: request.user_agent, authorize:,
      ) do |locked_actor|
        current = OperatorCapabilityGrant.find(grant.id)
        current.revoke!(by: locked_actor, reason_code:)
        { "grant_public_id" => current.public_id }
      rescue OperatorCapabilityGrant::LastCapabilityHolderError
        { "grant_public_id" => grant.public_id, "rejection" => "last_holder" }
      rescue OperatorCapabilityGrant::AlreadyRevokedError
        { "grant_public_id" => grant.public_id, "rejection" => "already_revoked" }
      end
    end
  end
end

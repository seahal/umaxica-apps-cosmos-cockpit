# frozen_string_literal: true

# Records the audit intent before the mutation and commits its receipt with the grant change.
class OrgIamAuditedCommitter
  class InvalidRequest < StandardError; end

  class OperationConflict < StandardError; end

  class LastHolderRejected < StandardError; end

  Result = Data.define(:status, :outcome)

  def self.call(...) = new(...).call
  public_class_method :call

  def initialize(actor:, subject:, token:, evidence:, operation_id:, operation_kind:, request_digest:,
                 reason_code:, metadata:, request_id:, ip_address:, user_agent:, authorize:, &mutation)
    @actor = actor
    @subject = subject
    @token = token
    @evidence = evidence
    @operation_id = operation_id
    @operation_kind = operation_kind
    @request_digest = request_digest
    @reason_code = reason_code
    @metadata = metadata
    @request_id = request_id
    @ip_address = ip_address
    @user_agent = user_agent
    @authorize = authorize
    @mutation = mutation
  end

  public

  def call
    raise InvalidRequest unless @operation_id.is_a?(String) &&
      OrgAdministrativeAudit::OPERATION_ID_FORMAT.match?(@operation_id)

    intent = nil
    outcome =
      OrgZenithRecord.connected_to(role: :writing) do
        @actor.with_lock do
          next unless StepUpEvidenceVerifier.call(actor: @actor, token: @token, evidence: @evidence) &&
            @authorize.call(@actor)

          existing = OrgIamOperationOutcome.find_by(operation_id: @operation_id)
          next verify_replay!(existing) if existing

          recorded = find_audit
          next recorded_rejection(recorded) if recorded

          intent = write_intent!
          result = @mutation.call(@actor)
          next result if result.key?("rejection")

          OrgIamOperationOutcome.create!(
            operation_id: @operation_id, operation_kind: @operation_kind, actor_public_id: @actor.public_id,
            subject_public_id: @subject.public_id, request_digest: @request_digest, result:,
          )
        end
      end
    return Result.new(status: :denied, outcome: nil) unless outcome
    return Result.new(status: :indeterminate, outcome: nil) if outcome == :pending

    return finish_rejection(outcome, intent) if outcome.is_a?(Hash)

    finish(outcome, intent)
  rescue ActiveRecord::RecordNotUnique
    Result.new(status: :indeterminate, outcome: nil)
  end

  private

  def action
    { "grant" => "iam.capability.granted", "revoke" => "iam.capability.revoked" }.fetch(@operation_kind)
  end

  def find_audit
    Chronicle.find_by(event_uuid: @operation_id)
  rescue ActiveRecord::ActiveRecordError => e
    raise OrgAdministrativeAudit::IntentUnavailableError, e.class.name
  end

  def write_intent!
    ChronicleIntentWriter.call(
      event_uuid: @operation_id, action:, actor: @actor, subject: @subject, reason: @reason_code,
      metadata: @metadata, request_id: @request_id, ip_address: @ip_address, user_agent: @user_agent,
    )
  rescue ActiveRecord::RecordInvalid => e
    raise ActiveRecord::RecordNotUnique if e.record.errors.of_kind?(:event_uuid, :taken)

    raise OrgAdministrativeAudit::IntentUnavailableError, e.class.name
  rescue ActiveRecord::RecordNotUnique
    raise
  rescue ActiveRecord::ActiveRecordError => e
    raise OrgAdministrativeAudit::IntentUnavailableError, e.class.name
  end

  def verify_replay!(outcome)
    unless outcome.operation_kind == @operation_kind && outcome.actor_public_id == @actor.public_id &&
        outcome.subject_public_id == @subject.public_id && outcome.request_digest == @request_digest
      raise OperationConflict
    end

    outcome
  end

  def recorded_rejection(recorded)
    return :pending unless recorded.result == "failed" && recorded.changeset.key?("rejection")

    unless recorded.action == action && recorded.actor_id == @actor.id &&
        recorded.subject_id == @subject.id && recorded.reason == @reason_code &&
        recorded.metadata == ChronicleRecordPolicy.sanitize(@metadata)
      raise OperationConflict
    end

    recorded.changeset
  end

  def finish_rejection(result, intent)
    if intent
      ChronicleResultWriter.call(
        chronicle: intent, result: "failed", event_uuid: @operation_id, request_id: @request_id,
        action:, actor: @actor, subject: @subject, changeset: result,
      )
    end
    raise LastHolderRejected if result.fetch("rejection") == "last_holder"

    raise OperationConflict
  rescue ActiveRecord::ActiveRecordError
    Result.new(status: :audit_unconfirmed, outcome: nil)
  end

  def finish(outcome, intent)
    if intent
      ChronicleResultWriter.call(
        chronicle: intent, result: "succeeded", event_uuid: @operation_id, request_id: @request_id,
        action:, actor: @actor, subject: @subject, changeset: outcome.result,
      )
    end
    recorded = intent || find_audit
    status = (recorded&.result == "succeeded") ? :confirmed : :audit_unconfirmed
    Result.new(status:, outcome:)
  rescue ActiveRecord::ActiveRecordError
    Result.new(status: :audit_unconfirmed, outcome:)
  end
end

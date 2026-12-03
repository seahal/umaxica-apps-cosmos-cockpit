# frozen_string_literal: true

require "digest"

# Correlates an OP callback with the initiating browser and live RP session.
class RpStepUpCallback
  # The refused Step-Up is finished. return_path is a same-origin GET path, or nil.
  LoginRequired = Data.define(:return_path)

  class << self
    public

    def call(cell:, rp_session:, state:, issuer:, browser_nonce:, actor:, code:, error:)
      entry = RpStepUpCellRegistry.fetch(cell)
      return unless rp_session.is_a?(entry.session_class) &&
        state.is_a?(String) && BaseFapiVisaClient::NONCE.match?(state) &&
        browser_nonce.is_a?(String) && BaseFapiVisaClient::NONCE.match?(browser_nonce)

      entry.record_class.connected_to(role: :writing) do
        state_ref = entry.state_class.where(state_digest: Digest::SHA256.hexdigest(state)).pick(:public_id)
        unless state_ref
          record_unknown_state!(entry, rp_session, actor)
          next
        end

        browser_digest = Digest::SHA256.hexdigest(["op-mediated-step-up", cell.client_id, browser_nonce].join("\0"))
        return_target = nil
        dispatch = nil
        writer = RpStepUpStateTransitionWriter.new(cell:, state_ref:)
        result =
          writer.call(inspect_terminal: true) do |pending, session, binding, now|
            next unless matches_request?(
              pending, session, binding, now, entry:, rp_session:,
            )

            reason = rejection_reason(pending, entry.status_class::PENDING, browser_digest:, issuer:, code:, error:)
            if reason
              record_rejected_attempt!(entry, pending.public_id, binding.identity_binding.subject, now, reason)
              next
            end

            classified = classify_pending(entry, pending, now, code:, error:)
            dispatch = classified.fetch(:dispatch)
            return_target = classified.fetch(:return_target)
            classified.fetch(:decision)
          end
        next return_target if result.outcome == :cancelled
        next login_required(return_target) if result.outcome == :login_required
        next unless result.outcome == :dispatching

        complete_exchange(cell:, entry:, dispatch:, actor:, code:, writer:)
      end
    end

    private

    def classify_pending(entry, pending, now, code:, error:)
      if pending.expires_at <= now
        { decision: decision(entry.status_class::EXPIRED, "expired", "step_up.expired", :expired),
          dispatch: nil,
          return_target: nil, }
      elsif code
        { decision: decision(entry.status_class::DISPATCHING, "dispatch_started", nil, :dispatching),
          dispatch: pending,
          return_target: nil, }
      elsif error == "access_denied"
        { decision: decision(entry.status_class::CANCELLED, "user_cancelled", "step_up.cancelled", :cancelled),
          dispatch: nil,
          return_target: pending.return_target, }
      elsif error == "login_required"
        { decision: decision(entry.status_class::REFUSED, "op_error", "step_up.refused", :login_required),
          dispatch: nil,
          return_target: pending.return_target, }
      else
        { decision: decision(entry.status_class::REFUSED, "op_error", "step_up.refused", :refused),
          dispatch: nil,
          return_target: nil, }
      end
    end

    def login_required(return_target)
      LoginRequired.new(return_path: RpTargetLinkUri.normalize(return_target))
    end

    def rejection_reason(pending, pending_status_id, browser_digest:, issuer:, code:, error:)
      unless ActiveSupport::SecurityUtils.secure_compare(pending.browser_binding_digest, browser_digest)
        return "foreign_browser"
      end
      return "state_mismatch" unless pending.issuer == issuer && valid_response?(code, error)
      return "duplicate_callback" unless pending.state_id == pending_status_id

      nil
    end

    def valid_response?(code, error)
      return error.is_a?(String) && error.present? if code.nil?

      error.nil? && code.is_a?(String) && code.present? && code.bytesize <= 512
    end

    def complete_exchange(cell:, entry:, dispatch:, actor:, code:, writer:)
      exchange = RpStepUpCodeExchange.call(cell:, state: dispatch, code:)
      verification = exchange.verification
      unless verification.success?
        Rails.logger.warn(
          JitLogEvent.format("oidc.step_up.id_token_refused", realm: cell.realm, reason: verification.detail),
        )
      end
      RpStepUpEvidenceInstaller.call(cell:, actor:, exchange:, writer:)
    rescue BaseFapiVisaClient::StepUpCodeRefused
      writer.call do |state|
        next unless state.state_id == entry.status_class::DISPATCHING

        decision(entry.status_class::REFUSED, "op_error", "step_up.refused", :refused)
      end
      nil
    rescue BaseFapiVisaClient::ExchangeFailed, OidcOpJwksClient::FetchError,
           Oidc::AcmeServiceOrigin::ConfigurationUnavailable, StepUpPkceVerifierCipherAdapter::InvalidCiphertext
      writer.call do |state|
        next unless state.state_id == entry.status_class::DISPATCHING

        decision(entry.status_class::INDETERMINATE, "exchange_timeout", "step_up.indeterminate", :indeterminate)
      end
      raise AccessOpDataUnavailableError
    end

    def matches_request?(pending, session, binding, now, entry:, rp_session:)
      session.id == rp_session.id && session.public_id == rp_session.public_id &&
        session.revoked_at.nil? && session.absolute_expires_at > now && binding.revoked_at.nil? &&
        pending.initiating_generation == session.installed_generation &&
        pending.issuer == binding.issuer && pending.client_id == entry.cell.client_id
    end

    def record_unknown_state!(entry, rp_session, actor)
      return unless actor.is_a?(entry.actor_class)

      entry.record_class.transaction do
        session = entry.session_class.includes(op_session_binding: :identity_binding).lock
          .find_by(id: rp_session.id, public_id: rp_session.public_id)
        now = entry.record_class.database_now
        next unless session&.active?(now:)

        identity = session.op_session_binding.identity_binding
        next unless identity.subject == actor.public_id

        # The RP session public ID is also the browser credential.
        context_ref = Digest::SHA256.hexdigest("step-up-unknown-state\0#{session.public_id}").first(21)
        record_rejected_attempt!(entry, context_ref, identity.subject, now, "state_mismatch")
      end
    end

    def record_rejected_attempt!(entry, context_ref, subject_ref, now, reason_code)
      attributes = {
        event_type: "step_up.attempt_rejected",
        reason_code:,
        context_ref:,
        realm: entry.cell.realm.upcase,
        client_id: entry.cell.client_id,
      }
      model = StepUpAuditOutboxSourcesRegistry::SOURCES.fetch(entry.audit_source_key).first
      return if model.exists?(attributes)

      StepUpAuditOutboxWriter.call(
        **attributes, source_key: entry.audit_source_key, subject_ref:,
                      payload: { context_ref:, rejection_code: reason_code }, occurred_at: now,
      )
    end

    def decision(status_id, reason, event, outcome)
      RpStepUpStateTransitionWriter::Decision.new(
        to_status_id: status_id, reason_code: reason, event_type: event, payload: nil, outcome:,
      )
    end
  end
end

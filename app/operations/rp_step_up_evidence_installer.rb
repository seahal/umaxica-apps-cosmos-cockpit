# frozen_string_literal: true

require "digest"

class RpStepUpEvidenceInstaller
  class << self
    public

    def call(cell:, actor:, verification:, writer:)
      entry = RpStepUpCellRegistry.fetch(cell)
      status = entry.status_class
      return_target = nil
      result =
        writer.call do |state, session, binding, now|
          next unless state.state_id == status::DISPATCHING

          claims = verification.payload if verification.success?
          live_actor = current_actor(entry, actor) if claims
          if valid_session?(entry, state, session, binding, now) &&
              valid_claims?(entry, binding, live_actor, claims, now)
            install!(entry, state, session, claims)
            return_target = state.return_target
            decision(status::INSTALLED, "completed", "step_up.installed", :installed)
          else
            decision(status::REFUSED, "op_error", "step_up.refused", :refused)
          end
        end
      return_target if result.outcome == :installed
    end

    private

    def current_actor(entry, actor)
      model = entry.actor_class
      return unless actor.is_a?(model)

      model.connection_class_for_self.connected_to(role: :writing) do
        model.find_by(id: actor.id, public_id: actor.public_id)
      end
    end

    def valid_session?(entry, state, session, binding, now)
      dispatch = entry.transition_class.find_by(owner: state, to_state_id: entry.status_class::DISPATCHING)
      dispatch && now < dispatch.occurred_at + RpStepUpDispatchRecoveryOperation::DISPATCH_DEADLINE &&
        state.expires_at > now && session.absolute_expires_at > now &&
        session.revoked_at.nil? && binding.revoked_at.nil? &&
        session.authentication_evidence&.authentication_context == AuthenticationContextValue::NORMAL_KEY &&
        state.initiating_generation == session.installed_generation &&
        state.issuer == binding.issuer && state.client_id == binding.client_id &&
        binding.client_id == entry.cell.client_id && binding.realm == entry.cell.realm
    end

    def valid_claims?(entry, binding, actor, claims, now)
      identity = binding.identity_binding
      return false unless valid_identity?(identity, binding) && claims &&
        actor.is_a?(entry.actor_class) && actor.login_allowed? && !actor.deactivated?

      time = claims["auth_time"]
      claims["acr"] == StepUpEvidenceResolver::STEP_UP_ACR &&
        claims["sid"] == binding.sid && claims["sub"] == identity.subject && claims["iss"] == identity.issuer &&
        OidcSubject.accepted_for(actor).include?(identity.subject) &&
        epoch_matches?(actor, claims) && methods_allowed?(entry, actor, claims.fetch("amr")) &&
        time.is_a?(Integer) && time <= now.to_i && now.to_i < time + StepUpEvidenceValue::MAX_AGE_SECONDS
    end

    def valid_identity?(identity, binding)
      identity && identity.principal.disabled_at.nil? &&
        identity.client_id == binding.client_id && identity.realm == binding.realm &&
        identity.issuer == binding.issuer
    end

    def epoch_matches?(actor, claims)
      !actor.is_a?(Client) || actor.authentication_epoch == claims["authentication_epoch"]
    end

    def methods_allowed?(entry, actor, methods)
      BaseStepUpMethodPolicy.allows_evidence?(
        realm: entry.cell.realm, security_mode_id: actor.security_mode_id, amr: methods,
      )
    end

    def install!(entry, state, session, claims)
      model = (entry.resource_type == "client") ? RpBaseAppSessionStepUpEvidence : RpBaseOrgSessionStepUpEvidence
      evidence = model.find_or_initialize_by(rp_session_id: session.id)
      evidence.update!(
        rp_step_up_state: state, acr: claims.fetch("acr"), amr: claims.fetch("amr"),
        auth_time: claims.fetch("auth_time"), id_token_jti_digest: Digest::SHA256.hexdigest(claims.fetch("jti")),
      )
    end

    def decision(status, reason, event, outcome)
      RpStepUpStateTransitionWriter::Decision.new(
        to_status_id: status, reason_code: reason, event_type: event, payload: nil, outcome:,
      )
    end
  end
end

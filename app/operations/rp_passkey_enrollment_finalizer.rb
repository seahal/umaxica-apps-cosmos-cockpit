# frozen_string_literal: true

# Commits an Access-verified candidate only from the originating App RP session.
class RpPasskeyEnrollmentFinalizer
  class TransactionConflict < StandardError; end

  class << self
    public

    def call(actor:, session:, browser_binding:, reference:)
      return :refused unless actor.is_a?(Client) && actor.persisted? &&
        session.is_a?(RpBaseAppSession) && session.persisted?
      return :refused unless browser_binding.is_a?(String) && /\A[A-Za-z0-9_-]{43}\z/.match?(browser_binding)
      return :refused unless reference.is_a?(String) && /\A[0-9a-f]{64}\z/.match?(reference)

      new(actor:, session:, browser_binding:, reference:).call
    end
  end

  def initialize(actor:, session:, browser_binding:, reference:)
    @actor = actor
    @session = session
    @browser_digest = Digest::SHA256.hexdigest(browser_binding)
    @result_digest = Digest::SHA256.hexdigest(reference)
  end

  public

  def call
    RpBaseAppRecord.connected_to(role: :writing) do
      AppZenithRecord.connected_to(role: :writing) do
        if RpBaseAppRecord.lease_connection.transaction_open? || AppZenithRecord.lease_connection.transaction_open?
          raise TransactionConflict, "Passkey enrollment must own its transactions"
        end

        RpBaseAppRecord.transaction do
          enrollment = @actor.with_lock { commit_locked }
          next :refused unless enrollment

          if enrollment.status == "candidate_received"
            enrollment.transition!(to: "completed", reason: "principal_commit_confirmed")
          end
          :completed
        end
      end
    end
  end

  private

  def commit_locked
    session = lock_live_session
    return unless session

    candidate = RpPasskeyEnrollmentCandidate.find_by(result_digest: @result_digest)
    return unless candidate

    enrollment = RpPasskeyEnrollment.lock.find_by(
      id: candidate.enrollment_id, rp_session_id: session.id, client_ref: @actor.public_id,
      browser_digest: @browser_digest,
    )
    return unless enrollment && %w(candidate_received completed).include?(enrollment.status)
    return enrollment if committed_receipt?(enrollment)
    return unless enrollment.status == "candidate_received" && enrollment.expires_at > RpBaseAppRecord.database_now

    if enrollment.bootstrap? && !StepUpBootstrapEligibilityQuery.for_app_session?(actor: @actor, session:)
      enrollment.transition!(to: "refused", reason: "first_method_no_longer_eligible")
      return
    end

    if @actor.client_passkeys.count >= ClientPasskey::MAX_PASSKEYS_PER_USER
      enrollment.transition!(to: "refused", reason: "principal_capacity_reached")
      return
    end
    credential = candidate.credential
    return refuse_duplicate_credential!(enrollment) if ClientPasskey.exists?(webauthn_id: credential.fetch("cid"))

    save_passkey!(credential, enrollment)
    enrollment
  rescue ActiveRecord::RecordInvalid => e
    raise unless e.record.is_a?(ClientPasskey) && e.record.errors.of_kind?(:webauthn_id, :taken)

    refuse_duplicate_credential!(enrollment)
  rescue ActiveRecord::RecordNotUnique => e
    constraint = e.cause.result&.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME) if e.cause.is_a?(PG::UniqueViolation)
    raise unless constraint == "index_client_passkeys_on_webauthn_id"

    refuse_duplicate_credential!(enrollment)
  end

  def refuse_duplicate_credential!(enrollment)
    enrollment.transition!(to: "refused", reason: "credential_already_registered")
    nil
  end

  def lock_live_session
    return unless @actor.login_allowed? && !@actor.deactivated?

    binding = RpBaseAppOpSessionBinding.includes(identity_binding: :principal)
      .lock.find_by(id: @session.op_session_binding_id)
    return unless OidcSubject.accepted_for(@actor).include?(binding&.identity_binding&.subject)
    return unless binding.identity_binding.principal.disabled_at.nil?

    session = RpBaseAppSession.lock.find_by(
      id: @session.id, public_id: @session.public_id, op_session_binding_id: binding.id,
    )
    session if session&.active?(now: RpBaseAppRecord.database_now)
  end

  def committed_receipt?(enrollment)
    ClientPasskeyAuditOutbox.exists?(
      operation_ref: enrollment.public_id, event_type: "passkey.registered.settings",
      surface: "app", actor_ref: @actor.public_id,
    )
  end

  def save_passkey!(credential, enrollment)
    passkey = PasskeyRegistrationOperation.call!(
      actor: @actor, passkey_class: ClientPasskey, signed_record: credential.fetch("crd"),
      attributes: {
        webauthn_id: credential.fetch("cid"),
        public_key: Base64.urlsafe_decode64(credential.fetch("cpk")),
        sign_count: credential.fetch("cnt"),
        uv_verified_at: ClientPasskey.database_now,
        backup_eligibility: credential.fetch("be") ? "eligible" : "ineligible",
        backup_observation: credential.fetch("bs") ? "backed_up" : "not_backed_up",
      },
      audit: { event_type: "passkey.registered.settings", surface: "app", operation_ref: enrollment.public_id },
    )
    passkey.refresh_settings_mfa!(owner: @actor)
  end
end

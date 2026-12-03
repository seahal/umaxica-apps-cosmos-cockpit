# typed: false
# frozen_string_literal: true

class BaseFapiLoginExchangeOperation
  Result =
    Data.define(:outcome, :attempt_id, :claims, :id_token, :refresh_credential, :reservation) do
      def initialize(outcome:, attempt_id:, claims:, id_token: nil, refresh_credential: nil, reservation: nil)
        super
      end
    end
  FINAL_COMMIT_ALLOWANCE = 1.second
  MINIMUM_REMAINDER = BaseFapiVisaClient::HTTP_BUDGET + FINAL_COMMIT_ALLOWANCE.to_f
  WIRE_REFERENCE = /\A[A-Za-z0-9_-]{43}\z/
  PENDING_REFERENCE = /\Ap_[A-Za-z0-9_-]{21}\z/
  WIRE_ERROR = /\A[a-z_]{1,64}\z/

  def initialize(origin:, redirect_uri:, realm: :app)
    @origin = origin
    @pending_protocol = FeatureFlags.enabled?(:base_sign_in_completion_available)
    @redirect_uri = redirect_uri
    @attempt_model = RpLoginAttemptPersistence.model_for(realm)
    @visa = BaseFapiVisaClient.new(origin:, realm:)
  end

  public

  def call(handle:, state:, issuer:, code:, error:, active_session_id:)
    return refused unless issuer == @origin.origin && state.is_a?(String) && WIRE_REFERENCE.match?(state)
    return refused unless valid_response?(code, error)

    digest = @attempt_model.handle_digest!(handle)
    claim = claim_response(digest:, state:, error:, active_session_id:)
    return claim if claim.is_a?(Result)

    exchange(claim, code)
  rescue RpLoginAttempt::InvalidHandle, ActiveRecord::ActiveRecordError
    refused
  end

  private

  def valid_response?(code, error)
    pattern = @pending_protocol ? PENDING_REFERENCE : WIRE_REFERENCE
    (error.nil? && code.is_a?(String) && pattern.match?(code)) ||
      (code.nil? && error.is_a?(String) && WIRE_ERROR.match?(error))
  end

  def claim_response(digest:, state:, error:, active_session_id:)
    @attempt_model.with_slot(digest) do
      attempt = @attempt_model.lock.find_by(
        client_id: @attempt_model::CLIENT_ID, issuer: @origin.origin, handle_digest: digest,
        state_digest: Digest::SHA256.digest(state),
      )
      next refused unless attempt && ActiveSupport::SecurityUtils.secure_compare(attempt.handle_digest, digest)

      now = @attempt_model.database_now
      if attempt.expires_at <= now
        attempt.transition_locked!("expired") if attempt.status == "pending"
        next refused
      end
      next(error ? refused : duplicate(attempt, active_session_id)) unless attempt.status == "pending"
      next refused if active_session_id

      if error || attempt.expires_at - now < MINIMUM_REMAINDER
        attempt.transition_locked!("failed")
        next refused
      end

      attempt.transition_locked!("exchanging") ? attempt : refused
    end
  end

  def duplicate(attempt, active_session_id)
    if attempt.status == "exchanging" && !active_session_id
      return Result.new(outcome: :processing, attempt_id: nil, claims: nil)
    end
    return refused unless attempt.is_a?(RpLoginAttempt) && attempt.status == "completed" && active_session_id &&
      RpLoginAttemptSession.joins(rp_session: :op_session_binding)
        .where(rp_sessions: { revoked_at: nil }, rp_op_session_bindings: { revoked_at: nil })
        .where("rp_sessions.absolute_expires_at > clock_timestamp()")
        .exists?(rp_login_attempt_id: attempt.id, rp_session_id: active_session_id)

    Result.new(outcome: :already_completed, attempt_id: nil, claims: nil)
  end

  def exchange(attempt, code)
    sender = BaseFapiVisaClient::Sender.new(version: attempt.sender_key_version, thumbprint: attempt.dpop_jkt)
    return exchange_ordinary(attempt, code, sender) unless @pending_protocol

    reservation = @visa.redeem_reservation(code:, redirect_uri: @redirect_uri, verifier: attempt.verifier, sender:)
    unless reservation["reservation"].is_a?(String) && reservation["subject"].is_a?(String) &&
        reservation["deadline_at"].is_a?(String) && reservation["revision"] == 0
      return fail_exchange(attempt, reason: "reservation_invalid", error: "invalid_response")
    end

    Result.new(outcome: :pending, attempt_id: attempt.id, claims: nil, reservation:)
  rescue BaseFapiVisaClient::ExchangeFailed, OidcOpJwksClient::FetchError,
         Oidc::AcmeServiceOrigin::ConfigurationUnavailable => e
    # ExchangeFailed messages are fixed literals in BaseFapiVisaClient and tell its checks apart.
    detail = e.message if e.is_a?(BaseFapiVisaClient::ExchangeFailed)
    fail_exchange(attempt, reason: "redemption_failed", error: e.class.name, detail:)
  end

  def exchange_ordinary(attempt, code, sender)
    redemption = @visa.redeem(code:, redirect_uri: @redirect_uri, verifier: attempt.verifier, sender:)
    verification = OidcOpIdTokenVerifier.new(
      id_token: redemption.id_token, client_id: @attempt_model::CLIENT_ID, realm: @attempt_model::REALM,
      issuer: @origin.origin,
      expected_nonce: attempt.nonce, jwks_client: OidcOpJwksClient.for_jwks_uri(@origin.jwks_uri), fapi: true,
    ).call
    unless verification.success?
      return fail_exchange(attempt, reason: "id_token_rejected", error: verification.error, detail: verification.detail)
    end

    Result.new(
      outcome: :verified, attempt_id: attempt.id, claims: verification.payload,
      id_token: redemption.id_token, refresh_credential: redemption.refresh_credential,
    )
  end

  # Logs only the fixed reason, the verifier's error/detail codes or the exception class, never
  # tokens, codes or identifiers, so an interrupted sign-in can be diagnosed.
  def fail_exchange(attempt, reason:, error:, detail: nil)
    Rails.logger.warn(
      JitLogEvent.format("oidc.base_fapi.login_exchange_failed", reason:, error:, detail:),
    )
    @attempt_model.with_slot(attempt.handle_digest) do
      current = @attempt_model.lock.find_by(id: attempt.id, status: "exchanging")
      current&.transition_locked!("failed")
    end
    refused
  end

  def refused
    Result.new(outcome: :interrupted, attempt_id: nil, claims: nil)
  end
end

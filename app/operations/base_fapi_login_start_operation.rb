# typed: false
# frozen_string_literal: true

class BaseFapiLoginStartOperation
  Result = Data.define(:outcome, :location, :handle)
  ATTEMPT_TTL = 30.minutes

  def initialize(origin:, redirect_uri:, return_path:, prompt:, realm: :app)
    @origin = origin
    @redirect_uri = redirect_uri
    @return_path = return_path
    @prompt = prompt
    @realm = realm
    @attempt_model = RpLoginAttemptPersistence.model_for(realm)
    @visa = BaseFapiVisaClient.new(origin:, realm:)
  end

  public

  def call(handle:, restart_id: nil)
    return refused(:missing_handle) if handle.nil? && restart_id

    handle = SecureRandom.urlsafe_base64(32) if handle.nil?
    digest = @attempt_model.handle_digest!(handle)
    state = SecureRandom.urlsafe_base64(32)
    sender = @visa.sender
    attempt = admit(digest:, state:, sender:, restart_id:)
    return refused(:conflict) unless attempt

    send_par(attempt:, state:, sender:, handle:)
  rescue RpLoginAttempt::InvalidHandle
    refused(:invalid_handle)
  rescue ActiveRecord::RecordNotUnique
    refused(:conflict)
  rescue BaseFapiVisaClient::ExchangeFailed, ActiveRecord::ActiveRecordError
    refused(:interrupted)
  end

  private

  def admit(digest:, state:, sender:, restart_id:)
    @attempt_model.with_slot(digest) do
      current = @attempt_model.active.lock.find_by(client_id: @attempt_model::CLIENT_ID, handle_digest: digest)
      now = @attempt_model.database_now
      if current && !current.live?(now:)
        current.transition_locked!("expired")
        current = nil
      end

      next unless admit_successor?(current, restart_id:)

      @attempt_model.create!(
        handle_digest: digest,
        state_digest: Digest::SHA256.digest(state),
        client_id: @attempt_model::CLIENT_ID,
        issuer: @origin.origin,
        nonce: SecureRandom.urlsafe_base64(32),
        verifier: SecureRandom.urlsafe_base64(32),
        sender_key_version: sender.version,
        dpop_jkt: sender.thumbprint,
        return_path: @return_path,
        status: "pending",
        created_at: now,
        expires_at: now + ATTEMPT_TTL,
      )
    end
  end

  def admit_successor?(current, restart_id:)
    return current && current.id == restart_id && current.transition_locked!("cancelled") if restart_id

    current.nil?
  end

  def send_par(attempt:, state:, sender:, handle:)
    challenge = Base64.urlsafe_encode64(Digest::SHA256.digest(attempt.verifier), padding: false)
    fields = { redirect_uri: @redirect_uri, state:, nonce: attempt.nonce, challenge:, sender:, prompt: @prompt }
    location = @visa.push(**fields)
    return refused(:interrupted) unless recheck_pending(attempt)

    Result.new(outcome: :accepted, location:, handle:)
  rescue BaseFapiVisaClient::ExchangeFailed => e
    recheck_pending(attempt, failed: true)
    refused(e.is_a?(BaseFapiVisaClient::Unavailable) ? :unavailable : :interrupted)
  end

  def recheck_pending(attempt, failed: false)
    @attempt_model.with_slot(attempt.handle_digest) do
      current = @attempt_model.lock.find_by(id: attempt.id, status: "pending")
      next false unless current&.live?(now: @attempt_model.database_now)
      next current.transition_locked!("failed") if failed

      true
    end
  end

  def refused(outcome)
    Result.new(outcome:, location: nil, handle: nil)
  end
end

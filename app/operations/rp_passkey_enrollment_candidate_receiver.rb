# frozen_string_literal: true

# Accepts a candidate from the authenticated settings enrollment API.
class RpPasskeyEnrollmentCandidateReceiver
  class VerificationUnavailable < StandardError; end

  Result = Data.define(:reference)
  RESULT_KEY_SALT = "base-app-passkey-enrollment-result-v1"

  class << self
    public

    def call(reference:, client_ref:, ceremony_digest:, credential:)
      return unless reference.is_a?(String) && /\A[A-Za-z0-9_-]{43}\z/.match?(reference)

      new(attempt_digest: Digest::SHA256.hexdigest(reference), client_ref:, ceremony_digest:, credential:).call
    end
  end

  def initialize(attempt_digest:, client_ref:, ceremony_digest:, credential:)
    @attempt_digest = attempt_digest
    @client_ref = client_ref
    @ceremony_digest = ceremony_digest
    @credential = credential
  end

  public

  def call
    return unless @credential.fetch("uv") == true && [true, false].include?(@credential.fetch("bs"))

    record = ClientAuthCredentialRecordVerifier.new(token: @credential.fetch("crd")).call
    raise VerificationUnavailable, "Credential record verification unavailable" if record.unavailable?
    return unless record.verified? && matching_record?(record.claims)

    AppZenithRecord.connected_to(role: :writing) do
      actor = Client.find_by(public_id: @client_ref)
      return unless actor

      actor.with_lock do
        return unless actor.login_allowed? && !actor.deactivated? &&
          actor.webauthn_user_handle == record.claims["user_handle"]

        RpBaseAppRecord.connected_to(role: :writing) do
          RpBaseAppRecord.transaction { receive_locked }
        end
      end
    end
  end

  private

  def matching_record?(claims)
    claims.values_at("sub", "credential_id", "public_key", "user_handle", "backup_eligible", "sign_count") ==
      [@client_ref, *@credential.values_at("cid", "cpk", "uh", "be", "cnt")]
  end

  def receive_locked
    enrollment = RpPasskeyEnrollment.find_by(attempt_digest: @attempt_digest, client_ref: @client_ref)
    return unless enrollment

    session = RpBaseAppSession.find_by(id: enrollment.rp_session_id)
    return unless session

    binding = RpBaseAppOpSessionBinding.lock.find_by(id: session.op_session_binding_id)
    return unless binding

    session.lock!
    enrollment.lock!
    now = RpBaseAppRecord.database_now
    return unless enrollment.rp_session_id == session.id && session.op_session_binding_id == binding.id &&
      session.active?(now:) && enrollment.expires_at > now
    return unless RpPasskeyEnrollmentAdmission.exists?(enrollment:, ceremony_digest: @ceremony_digest)

    persist_locked(enrollment)
  end

  def persist_locked(enrollment)
    fields = @credential.slice("cid", "cpk", "uh", "be", "bs", "cnt", "uv", "crd").sort.to_h
    digest = Digest::SHA256.hexdigest(JSON.generate(fields))
    key = Rails.application.key_generator.generate_key(RESULT_KEY_SALT, 32)
    reference = OpenSSL::HMAC.hexdigest("SHA256", key, "#{enrollment.public_id}:#{digest}")
    result_digest = Digest::SHA256.hexdigest(reference)

    case enrollment.status
    when "admitted"
      RpPasskeyEnrollmentCandidate.create!(enrollment:, credential: fields, candidate_digest: digest, result_digest:)
      enrollment.transition!(to: "candidate_received", reason: "candidate_verified")
    when "candidate_received"
      return unless RpPasskeyEnrollmentCandidate.exists?(enrollment:, candidate_digest: digest, result_digest:)
    else
      return
    end

    Result.new(reference:)
  end
end

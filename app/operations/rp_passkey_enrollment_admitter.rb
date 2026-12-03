# frozen_string_literal: true

# Redeems an issued attempt after the Access API request has been authenticated.
class RpPasskeyEnrollmentAdmitter
  Result = Data.define(:client_ref, :user_handle, :excluded_credentials, :expires_at)

  class << self
    public

    def call(reference:, ceremony_digest:)
      return unless reference.is_a?(String) && /\A[A-Za-z0-9_-]{43}\z/.match?(reference)
      return unless ceremony_digest.is_a?(String) && /\A[0-9a-f]{64}\z/.match?(ceremony_digest)

      new(attempt_digest: Digest::SHA256.hexdigest(reference), ceremony_digest:).call
    end
  end

  def initialize(attempt_digest:, ceremony_digest:)
    @attempt_digest = attempt_digest
    @ceremony_digest = ceremony_digest
  end

  public

  def call
    RpBaseAppRecord.connected_to(role: :writing) do
      enrollment = RpPasskeyEnrollment.find_by(attempt_digest: @attempt_digest)
      return unless enrollment

      AppZenithRecord.connected_to(role: :writing) do
        actor = Client.find_by(public_id: enrollment.client_ref)
        return unless actor

        actor.with_lock do
          RpBaseAppRecord.transaction { admit_locked(enrollment, actor) }
        end
      end
    end
  end

  private

  def admit_locked(enrollment, actor)
    return unless actor.login_allowed? && !actor.deactivated?

    session = RpBaseAppSession.find_by(id: enrollment.rp_session_id)
    return unless session

    binding = RpBaseAppOpSessionBinding.includes(identity_binding: :principal)
      .lock.find_by(id: session.op_session_binding_id)
    return unless binding

    session.lock!
    enrollment.lock!
    now = RpBaseAppRecord.database_now
    return unless valid?(enrollment, actor, session, binding, now)

    RpPasskeyEnrollmentAdmission.create!(enrollment:, ceremony_digest: @ceremony_digest)
    enrollment.transition!(to: "admitted", reason: "access_admitted")
    Result.new(
      client_ref: actor.public_id, user_handle: actor.webauthn_user_handle,
      excluded_credentials: actor.client_passkeys.order(:id).pluck(:webauthn_id), expires_at: enrollment.expires_at,
    )
  end

  def valid?(enrollment, actor, session, binding, now)
    enrollment.status == "issued" && enrollment.expires_at > now &&
      enrollment.client_ref == actor.public_id && enrollment.rp_session_id == session.id &&
      session.op_session_binding_id == binding.id && session.active?(now:) &&
      OidcSubject.accepted_for(actor).include?(binding.identity_binding&.subject) &&
      binding.identity_binding.principal.disabled_at.nil?
  end
end

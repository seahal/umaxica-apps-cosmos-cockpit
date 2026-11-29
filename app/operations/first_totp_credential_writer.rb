# frozen_string_literal: true

# The enrollment finalizer holds the Client lock and commits the completion receipt
# with the credential. Spending the setup code here prevents its reuse for Step-Up.
class FirstTotpCredentialWriter
  def self.call!(actor:, totp_seed:, totp_at:, operation_ref:)
    unless operation_ref.present? && totp_seed.is_a?(String) && /\A[A-Z2-7]{32}\z/.match?(totp_seed) &&
        totp_at.is_a?(Integer) && totp_at.positive? && (totp_at % 30).zero?
      raise ArgumentError, "Invalid verified authenticator enrollment"
    end

    ClientTotpCredential.create_for_user!(
      user: actor, private_key: totp_seed, last_otp_at: Time.zone.at(totp_at),
      user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
    )
  end
  public_class_method :call!
end

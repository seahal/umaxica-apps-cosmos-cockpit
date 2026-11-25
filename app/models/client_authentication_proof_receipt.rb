# typed: false
# frozen_string_literal: true

# Durable replay barrier for the narrowly scoped Access-to-Governance authentication API.
class ClientAuthenticationProofReceipt < AppZenithRecord
  OPERATIONS = %w(credential_lookup passkey_identity_lookup credential_commit registration_start registration_credential
                  social_authentication email_authentication_lookup email_authentication_commit
                  registration_cancellation secret_authentication step_up_totp_verify step_up_email_deliver).freeze

  validates :jti_digest, presence: true, length: { is: 64 }, uniqueness: true
  validates :operation, presence: true, length: { maximum: 32 }, inclusion: { in: OPERATIONS }
  validates :expires_at, :created_at, presence: true

  class << self
    public

    def consume!(jti:, operation:, expires_at:)
      raise ArgumentError, "unsupported authentication API operation" unless OPERATIONS.include?(operation.to_s)
      raise ArgumentError, "authentication API receipt requires app_zenith transaction" unless
        lease_connection.transaction_open?
      raise ArgumentError, "authentication API receipt requires a UUID jti" unless
        jti.to_s.match?(/\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i)

      transaction(requires_new: true) do
        create!(
          jti_digest: Digest::SHA256.hexdigest(jti.to_s),
          operation: operation.to_s,
          expires_at:,
          created_at: database_now,
        )
      end
      true
    rescue ActiveRecord::RecordNotUnique
      false
    rescue ActiveRecord::RecordInvalid => e
      raise unless e.record.errors.of_kind?(:jti_digest, :taken)

      false
    end
  end

  public

  def readonly? = persisted?
end

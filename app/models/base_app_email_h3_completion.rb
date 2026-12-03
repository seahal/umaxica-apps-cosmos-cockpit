# typed: false
# frozen_string_literal: true

# Immutable digest of the H3 message that committed a pending email registration.
class BaseAppEmailH3Completion < AppZenithRecord
  self.primary_key = :client_registration_id

  belongs_to :client_registration, inverse_of: false

  validates :payload_digest, presence: true, length: { is: 32 }
  validates :accepted_at, presence: true

  public

  def readonly? = persisted?

  def matches?(digest)
    digest.is_a?(String) && digest.bytesize == 32 &&
      ActiveSupport::SecurityUtils.secure_compare(payload_digest, digest)
  end
end

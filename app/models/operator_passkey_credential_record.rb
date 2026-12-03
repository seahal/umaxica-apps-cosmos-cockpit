# typed: false
# frozen_string_literal: true

# Immutable Access-signed credential record. Governance owns the account and credential lifecycle,
# but Access independently verifies its own registration signature before using the public key.
class OperatorPasskeyCredentialRecord < OrgPrincipalRecord
  belongs_to :operator_passkey, class_name: "OperatorPasskey", inverse_of: :credential_record

  validates :credential_record_jwt, presence: true, length: { maximum: 16_384 }
  validates :credential_record_digest, presence: true, length: { is: 64 }, uniqueness: true
  validates :version, inclusion: { in: [1] }
  validates :created_at, presence: true

  before_update { throw(:abort) }
  before_destroy { throw(:abort) }

  public

  def readonly? = persisted?
end

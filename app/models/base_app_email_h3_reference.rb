# typed: false
# frozen_string_literal: true

class BaseAppEmailH3Reference < AppZenithRecord
  self.primary_key = :client_registration_id

  belongs_to :client_registration, inverse_of: false

  FORMAT = /\A[A-Za-z0-9_-]{43}\z/
  class Invalid < StandardError; end

  validates :reference_digest, presence: true, length: { is: 32 }

  def self.issue!(registration:)
    unless lease_connection.transaction_open? && registration.pending? && registration.method_key == "email"
      raise Invalid, "H3 reference requires a pending email registration transaction"
    end

    reference = SecureRandom.urlsafe_base64(32)
    create!(client_registration: registration, reference_digest: digest!(reference))
    reference
  end
  public_class_method :issue!

  def self.digest!(reference)
    raise Invalid, "invalid H3 reference" unless reference.is_a?(String) && FORMAT.match?(reference)

    bytes = Base64.urlsafe_decode64(reference)
    unless bytes.bytesize == 32 && Base64.urlsafe_encode64(bytes, padding: false) == reference
      raise Invalid, "invalid H3 reference"
    end

    Digest::SHA256.digest(bytes)
  rescue ArgumentError
    raise Invalid, "invalid H3 reference"
  end
  public_class_method :digest!
end

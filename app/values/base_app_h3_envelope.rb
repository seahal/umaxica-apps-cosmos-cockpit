# typed: false
# frozen_string_literal: true

require "base64"
require "openssl"
require "securerandom"

module BaseAppH3Envelope
  class Invalid < StandardError; end

  PROTECTED = Base64.urlsafe_encode64(
    '{"alg":"RSA-OAEP-256","enc":"A256GCM","typ":"base-app-h3+jwe"}', padding: false,
  ).freeze
  H1_PROTECTED = Base64.urlsafe_encode64(
    '{"alg":"RSA-OAEP-256","enc":"A256GCM","typ":"base-app-email-h1+jwe"}', padding: false,
  ).freeze
  OAEP = { rsa_padding_mode: "oaep", rsa_oaep_md: "sha256", rsa_mgf1_md: "sha256" }.freeze
  MAX_PAYLOAD_BYTES = 24_000

  def self.decrypt(envelope, recipient_key: BaseAppH3DevelopmentKeys.recipient_private_key, protected: PROTECTED)
    unless envelope.is_a?(String) && envelope.bytesize.between?(1, 34_000)
      raise Invalid, "invalid H3 envelope size"
    end

    parts = envelope.split(".", -1)
    raise Invalid, "invalid H3 envelope header" unless parts.size == 5 && parts.shift == protected

    wrapped_key, nonce, encrypted, tag = parts.map { |segment| decode(segment) }
    unless wrapped_key.bytesize == (recipient_key.n.num_bits + 7) / 8 && nonce.bytesize == 12 &&
        tag.bytesize == 16 && encrypted.bytesize.between?(1, MAX_PAYLOAD_BYTES)
      raise Invalid, "invalid H3 envelope fields"
    end

    key = recipient_key.decrypt(wrapped_key, OAEP)
    raise Invalid, "invalid H3 envelope key" unless key.bytesize == 32

    cipher = OpenSSL::Cipher.new("aes-256-gcm").decrypt
    cipher.key = key
    cipher.iv = nonce
    cipher.auth_tag = tag
    cipher.auth_data = protected
    cipher.update(encrypted) + cipher.final
  rescue OpenSSL::OpenSSLError, ArgumentError
    raise Invalid, "invalid H3 envelope"
  end
  public_class_method :decrypt

  def self.decode(segment)
    raise Invalid, "invalid H3 envelope encoding" unless segment.match?(/\A[A-Za-z0-9_-]+\z/)

    decoded = Base64.urlsafe_decode64(segment)
    raise Invalid, "invalid H3 envelope encoding" unless Base64.urlsafe_encode64(decoded, padding: false) == segment

    decoded
  end
  private_class_method :decode
end

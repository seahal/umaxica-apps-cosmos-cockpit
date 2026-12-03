# typed: false
# frozen_string_literal: true

# FIXME: Rename to a role-based class name (e.g. BaseAppEmailRegistrationStartMessage) instead of ADR handoff number H1.
class BaseAppEmailH1Message
  class Invalid < StandardError; end

  class Unavailable < StandardError; end

  TYPE = "base-app-email-h1+jws"
  HEADER_FIELDS = %w(alg kid typ).freeze
  SEGMENT = /\A[A-Za-z0-9_-]+\z/

  def initialize(jwks_client: OidcOpJwksClient.for_jwks_uri(ClientRegistrationPeerValue.auth_jwks_uri))
    @jwks_client = jwks_client
  end

  public

  def verify_and_decrypt(envelope:, signature:)
    unless envelope.is_a?(String) && signature.is_a?(String) && envelope.ascii_only? &&
        envelope.bytesize + signature.bytesize <= 2_048
      raise Invalid, "invalid H1 size"
    end

    check_signature!(envelope, signature)
    plaintext = BaseAppH3Envelope.decrypt(
      envelope, recipient_key: BaseAppH3DevelopmentKeys.h1_recipient_private_key, protected: BaseAppH3Envelope::H1_PROTECTED,
    )
    claims = JSON.parse(plaintext)
    raise Invalid, "invalid H1 claims" unless claims.is_a?(Hash)

    claims
  rescue BaseAppH3Envelope::Invalid, OpenSSL::OpenSSLError, ArgumentError, JSON::ParserError
    raise Invalid, "invalid H1 message"
  rescue BaseAppH3DevelopmentKeys::Unavailable, OidcOpJwksClient::FetchError
    raise Unavailable, "H1 verification unavailable"
  end

  private

  def check_signature!(envelope, signature)
    parts = signature.split(".", -1)
    unless parts.size == 3 && parts[1].empty?
      raise Invalid, "invalid H1 detached signature"
    end

    protected_segment, _, bytes = parts
    header = JSON.parse(decode(protected_segment))
    unless header.is_a?(Hash) && header.keys.sort == HEADER_FIELDS &&
        header["alg"] == "PS256" && header["typ"] == TYPE && header["kid"].is_a?(String) && header["kid"].present?
      raise Invalid, "invalid H1 signature header"
    end

    lookup = @jwks_client.lookup(header.fetch("kid"))
    raise Unavailable, "H1 Auth verification key unavailable" if lookup.unavailable?
    raise Invalid, "unknown H1 key" unless lookup.found?

    input = "#{protected_segment}.#{Base64.urlsafe_encode64(envelope, padding: false)}"
    return if lookup.key.verify_pss("SHA256", decode(bytes), input, salt_length: :digest, mgf1_hash: "SHA256")

    raise Invalid, "invalid H1 signature"

  end

  def decode(segment)
    raise Invalid, "invalid H1 encoding" unless SEGMENT.match?(segment)

    bytes = Base64.urlsafe_decode64(segment)
    raise Invalid, "invalid H1 encoding" unless Base64.urlsafe_encode64(bytes, padding: false) == segment

    bytes
  end
end

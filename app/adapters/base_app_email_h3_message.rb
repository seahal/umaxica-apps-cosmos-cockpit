# typed: false
# frozen_string_literal: true

require "jwt"

# FIXME: Rename to a role-based class name (e.g. BaseAppEmailRegistrationCredentialMessage) instead of ADR handoff number H3.
class BaseAppEmailH3Message
  class Invalid < StandardError; end

  class Unavailable < StandardError; end

  TYPE = "base-app-email-h3+jwt"
  TTL = 120
  CLAIMS = %w(iss aud iat exp jti ref reg cer crd bs).sort.freeze
  HEADER_FIELDS = %w(alg kid typ).freeze
  Result = Data.define(:handoff, :record, :payload_digest)

  def initialize(jwks_client: OidcOpJwksClient.for_jwks_uri(ClientRegistrationPeerValue.auth_jwks_uri))
    @jwks_client = jwks_client
  end

  public

  def verify(envelope:, reference:, now: Time.current)
    signed = BaseAppH3Envelope.decrypt(envelope)
    claims = verify_handoff(signed, now:)
    validate_binding!(claims, reference:)
    record = verify_record(claims.fetch("crd"), now:)
    raise Invalid, "H3 credential subject mismatch" unless record.fetch("sub") == claims.fetch("reg")

    Result.new(handoff: claims.freeze, record:, payload_digest: Digest::SHA256.digest(signed))
  rescue BaseAppH3Envelope::Invalid, BaseAppEmailH3Reference::Invalid, JWT::DecodeError, ArgumentError
    raise Invalid, "invalid H3 message"
  rescue BaseAppH3DevelopmentKeys::Unavailable, OidcOpJwksClient::FetchError
    raise Unavailable, "H3 verification unavailable"
  end

  private

  def verify_handoff(signed, now:)
    _, header = JWT.decode(signed, nil, false)
    unless header.keys.sort == HEADER_FIELDS && header["typ"] == TYPE &&
        header["alg"] == "PS256" && header["kid"].is_a?(String) && header["kid"].present?
      raise Invalid, "invalid H3 signature header"
    end

    lookup = @jwks_client.lookup(header.fetch("kid"))
    raise Unavailable, "Auth verification key unavailable" if lookup.unavailable?
    raise Invalid, "unknown H3 signature key" unless lookup.found?

    claims, = JWT.decode(signed, lookup.key, true, algorithms: ["PS256"], verify_expiration: false)
    validate_claims!(claims, now.to_i)
    claims
  end

  def validate_claims!(claims, now)
    raise Invalid, "invalid H3 claim set" unless claims.keys.sort == CLAIMS
    unless claims["iss"] == ClientRegistrationPeerValue.auth_origin &&
        claims["aud"] == ClientRegistrationPeerValue.base_origin &&
        claims["iat"].is_a?(Integer) && claims["exp"].is_a?(Integer) &&
        claims["exp"] == claims["iat"] + TTL && claims["exp"] > now && claims["iat"] <= now + 30
      raise Invalid, "invalid H3 issuer, audience or deadline"
    end
  end

  def validate_binding!(claims, reference:)
    expected = BaseAppEmailH3Reference.digest!(reference)
    actual = BaseAppEmailH3Reference.digest!(claims["ref"])
    unless ActiveSupport::SecurityUtils.secure_compare(expected, actual) &&
        claims["reg"].is_a?(String) && claims["reg"].match?(/\A[A-Za-z0-9_-]{21}\z/) &&
        claims["cer"].is_a?(String) && claims["cer"].match?(/\A[A-Za-z0-9_-]{43}\z/) &&
        claims["jti"].is_a?(String) && claims["jti"].match?(/\A[0-9a-f-]{36}\z/) && [true, false].include?(claims["bs"])
      raise Invalid, "invalid H3 binding"
    end
  end

  def verify_record(signed_record, now:)
    raise Invalid, "invalid H3 credential record" unless signed_record.is_a?(String) && signed_record.bytesize <= 16_384

    _, header = JWT.decode(signed_record, nil, false)
    unless header["kid"] == ClientAuthCredentialRecordVerifier::DEVELOPMENT_H3_KID
      raise Invalid, "H3 credential record requires its dedicated signing key"
    end

    checked = ClientAuthCredentialRecordVerifier.new(token: signed_record, now:).call
    raise Unavailable, "credential record key unavailable" if checked.unavailable?
    raise Invalid, "invalid H3 credential record" unless checked.verified?

    checked.claims
  end
end

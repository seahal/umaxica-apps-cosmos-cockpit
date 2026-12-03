# typed: false
# frozen_string_literal: true

require "jwt"

# Verifies the immutable Access-signed credential envelope before Governance stores it.
class ClientAuthCredentialRecordVerifier
  Result =
    Data.define(:status, :claims, :reason) do
      def verified? = status == :verified

      def unavailable? = status == :unavailable
    end

  TOKEN_TYPE = "base-auth-credential+jwt"
  # FIXME: Rename and replace DEVELOPMENT_H3_KID with a role-based, environment-agnostic key identifier.
  DEVELOPMENT_H3_KID = "development-auth-app-credential-record-ps256-v1"
  ALGORITHM = JitSecurityJwtJwk::ALGORITHM
  CLAIMS = %w(iss aud iat sub realm credential_id public_key user_handle backup_eligible sign_count version).freeze
  FORBIDDEN_HEADERS = %w(crit jku jwk x5u x5c zip).freeze

  def initialize(token:, jwks_client: OidcOpJwksClient.for_jwks_uri(ClientRegistrationPeerValue.auth_jwks_uri),
                 now: Time.current)
    @token = token
    @jwks_client = jwks_client
    @now = now.to_i
  end

  public

  def call
    return invalid("missing") unless token.is_a?(String) && token.present? && token.ascii_only? &&
      token.bytesize <= 16_384

    unverified, header = JWT.decode(token, nil, false)
    return invalid("header") unless valid_header?(header)
    return invalid("issuer") unless unverified.is_a?(Hash) &&
      unverified["iss"] == ClientRegistrationPeerValue.auth_origin

    verification = verification_key(header.fetch("kid"))
    return verification if verification.is_a?(Result)

    claims, = JWT.decode(token, verification, true, decode_options)
    failure = claim_error(claims)
    return invalid(failure) if failure

    Result.new(status: :verified, claims: claims.freeze, reason: nil)
  rescue BaseAppH3DevelopmentKeys::Unavailable
    Result.new(status: :unavailable, claims: nil, reason: "credential_record_key")
  rescue JWT::DecodeError, OpenSSL::PKey::PKeyError, ArgumentError, TypeError
    invalid("decode")
  end

  private

  attr_reader :token, :jwks_client, :now

  def verification_key(kid)
    return BaseAppH3DevelopmentKeys.record_public_key if kid == DEVELOPMENT_H3_KID

    lookup = jwks_client.lookup(kid)
    return Result.new(status: :unavailable, claims: nil, reason: lookup.reason) if lookup.unavailable?

    lookup.found? ? lookup.key : invalid("kid")
  end

  def valid_header?(header)
    header.is_a?(Hash) && header["alg"] == ALGORITHM && header["typ"] == TOKEN_TYPE &&
      header["kid"].is_a?(String) && header["kid"].present? &&
      (header.keys.map(&:to_s) & FORBIDDEN_HEADERS).empty?
  end

  def decode_options
    {
      algorithms: [ALGORITHM],
      required_claims: CLAIMS,
      verify_expiration: false,
      verify_not_before: false,
      verify_iat: false,
      verify_iss: true,
      iss: ClientRegistrationPeerValue.auth_origin,
      verify_aud: true,
      aud: ClientRegistrationPeerValue.base_origin,
      leeway: 0,
    }
  end

  def claim_error(claims)
    return "claim_set" unless claims.is_a?(Hash) && claims.keys.sort == CLAIMS.sort
    return "audience" unless claims["aud"] == ClientRegistrationPeerValue.base_origin
    return "realm" unless claims["realm"] == "app"
    return "subject" unless claims["sub"].is_a?(String) && claims["sub"].match?(/\A[A-Za-z0-9_-]{21}\z/)

    credential_claim_error(claims)
  end

  def credential_claim_error(claims)
    return "credential_id" unless claims["credential_id"].is_a?(String) &&
      base64url_within?(claims["credential_id"], 1023)
    return "public_key" unless claims["public_key"].is_a?(String) && base64url_within?(claims["public_key"], 2048)
    return "user_handle" unless claims["user_handle"].is_a?(String) && base64url_within?(claims["user_handle"], 64)
    return "backup_eligible" unless [true, false].include?(claims["backup_eligible"])
    return "sign_count" unless claims["sign_count"].is_a?(Integer) && claims["sign_count"] >= 0
    return "version" unless claims["version"] == 1
    return "issued_at" unless claims["iat"].is_a?(Integer) && claims["iat"] <= now + 30

    nil
  end

  def base64url_within?(value, max_bytes)
    return false unless value.match?(/\A[A-Za-z0-9_-]+\z/)

    Base64.urlsafe_decode64(value).bytesize.between?(1, max_bytes)
  rescue ArgumentError
    false
  end

  def invalid(reason)
    Result.new(status: :invalid, claims: nil, reason:)
  end
end

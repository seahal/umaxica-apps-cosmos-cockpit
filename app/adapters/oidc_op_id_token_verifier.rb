# typed: false
# frozen_string_literal: true

require "jwt"
require "digest"

# Verifies the owner-approved first-party Base RP front-channel ID Token profile.
class OidcOpIdTokenVerifier
  Result =
    Data.define(:success, :payload, :error, :detail) do
      def initialize(success:, payload:, error:, detail: nil) = super

      def success? = success
    end

  ALGORITHM = JitSecurityJwtJwk::ALGORITHM
  REQUIRED_CLAIMS = %w(iss sub aud exp iat auth_time nonce jti sid acr amr).freeze
  ALLOWED_CLAIMS = REQUIRED_CLAIMS.freeze
  RESOURCE_TYPE_BY_REALM = { "app" => "client", "org" => "operator" }.freeze
  APP_SUBJECT_PATTERN = /\A[A-Za-z0-9_-]{#{PublicId::GENERATION_SIZE}}\z/o
  MAX_LIFETIME_SECONDS = 2.minutes.to_i
  CLOCK_SKEW_LEEWAY_SECONDS = 30
  FAPI_REQUIRED_CLAIMS = (REQUIRED_CLAIMS + %w(nbf typ act)).freeze
  FAPI_APP_REQUIRED_CLAIMS = (FAPI_REQUIRED_CLAIMS + %w(authentication_epoch)).freeze
  FAPI_MAX_LIFETIME_SECONDS = 5.minutes.to_i

  def initialize(id_token:, client_id:, realm:, issuer:, jwks_client:, expected_nonce: nil, expected_nonce_digest: nil,
                 fapi: false, step_up: false)
    @id_token = id_token
    @client_id = require_string(client_id, "client_id")
    @realm = require_realm(realm)
    @issuer = require_string(issuer, "issuer")
    @expected_nonce_digest = nonce_digest(expected_nonce, expected_nonce_digest)
    @jwks_client = jwks_client
    @fapi = fapi
    @step_up = step_up
    validate_cell_binding!
  end

  public

  def call
    return failure("missing_id_token") if id_token.blank?
    return failure("invalid_id_token", detail: "size") if @fapi && id_token.bytesize > 8_192

    unverified_payload, header = JWT.decode(id_token, nil, false)
    return failure("invalid_header", detail: "header") unless valid_header?(header)
    return failure("invalid_id_token", detail: "issuer") unless
      unverified_payload.is_a?(Hash) && unverified_payload["iss"] == issuer

    lookup = jwks_client.lookup(header.fetch("kid"))
    return failure("key_unavailable", detail: "jwks_unavailable") if lookup.unavailable?
    return failure("invalid_id_token", detail: "kid_not_found") unless lookup.found?

    payload, = JWT.decode(id_token, lookup.key, true, decode_options)
    claim_failure = failed_claim_check(payload)
    return failure("invalid_id_token", detail: claim_failure) if claim_failure

    Result.new(success: true, payload:, error: nil)
  rescue JWT::DecodeError, JWT::VerificationError, OpenSSL::PKey::PKeyError, ArgumentError, TypeError => e
    failure("invalid_id_token", detail: e.class.name)
  end

  private

  attr_reader :id_token, :client_id, :realm, :issuer, :expected_nonce_digest, :jwks_client

  def nonce_digest(nonce, digest)
    return Digest::SHA256.hexdigest(require_string(nonce, "expected_nonce")) if digest.nil?
    return digest if nonce.nil? && digest.is_a?(String) && /\A[0-9a-f]{64}\z/.match?(digest)

    raise ArgumentError, "expected_nonce_digest is invalid"
  end

  def require_string(value, name)
    return value if value.is_a?(String) && value.present?

    raise ArgumentError, "#{name} must be a nonblank string"
  end

  def require_realm(value)
    normalized = value.to_s
    return normalized if RESOURCE_TYPE_BY_REALM.key?(normalized)

    raise ArgumentError, "unsupported RP realm"
  end

  def validate_cell_binding!
    return if RpCellBinding.for_client(client_id).realm == realm

    raise ArgumentError, "client_id is not registered for the RP realm"
  end

  def valid_header?(header)
    header.is_a?(Hash) && header["alg"] == ALGORITHM &&
      (!@fapi || header["typ"] == "id-token+jwt") &&
      header["kid"].is_a?(String) && header["kid"].present? &&
      (header.keys.map(&:to_s) & %w(crit jku jwk x5u x5c zip)).empty?
  end

  def decode_options
    {
      algorithms: [ALGORITHM],
      required_claims: @fapi ? fapi_required_claims : REQUIRED_CLAIMS,
      leeway: 0,
      verify_expiration: true,
      verify_not_before: false,
      verify_iat: false,
      verify_iss: true,
      iss: issuer,
      verify_aud: true,
      aud: client_id,
    }
  end

  def failed_claim_check(payload)
    return "payload_shape" unless payload.is_a?(Hash)
    return "claim_set" unless valid_claim_set?(payload)
    return "string_claims" unless valid_string_claims?(payload)
    return "time_claims" unless valid_time_claims?(payload)
    return "amr" unless valid_amr?(payload)
    return "aud" unless payload["aud"] == [client_id]
    return "iss" unless payload["iss"] == issuer
    return "profile_claims" if @fapi && !valid_fapi_claims?(payload)
    return "lifetime" unless lifetime_valid?(payload)
    return "auth_time" unless authentication_time_valid?(payload)
    return "nonce" unless secure_equal?(Digest::SHA256.hexdigest(payload["nonce"]), expected_nonce_digest)

    nil
  end

  def fapi_required_claims = (realm == "app") ? FAPI_APP_REQUIRED_CLAIMS : FAPI_REQUIRED_CLAIMS

  def valid_claim_set?(payload)
    if @fapi
      return fapi_required_claims.all? { |claim| payload.key?(claim) } &&
          (payload.keys - fapi_required_claims - ["azp"]).empty?
    end

    payload.keys.all? { |claim| ALLOWED_CLAIMS.include?(claim) } && ALLOWED_CLAIMS.all? { |claim| payload.key?(claim) }
  end

  def valid_fapi_claims?(payload)
    if realm == "app"
      epoch = payload["authentication_epoch"]
      return false unless epoch.is_a?(Integer) && epoch >= 0
    end

    payload["typ"] == "id-token+jwt" && payload["act"] == RESOURCE_TYPE_BY_REALM.fetch(realm) &&
      (!payload.key?("azp") || payload["azp"] == client_id) &&
      valid_fapi_subject?(payload["sub"]) &&
      accepted_fapi_acr?(payload["acr"]) && payload["nbf"].is_a?(Integer) &&
      payload["nbf"] < payload["exp"] && payload["nbf"] <= Time.current.to_i + CLOCK_SKEW_LEEWAY_SECONDS &&
      payload["auth_time"] <= payload["iat"]
  end

  def valid_fapi_subject?(subject)
    pattern = (realm == "org") ? Operator::PUBLIC_ID_FORMAT : APP_SUBJECT_PATTERN
    pattern.match?(subject)
  end

  def accepted_fapi_acr?(acr)
    return acr == StepUpEvidenceResolver::STEP_UP_ACR if @step_up

    acr.in?(%w(aal1 aal2))
  end

  def valid_string_claims?(payload)
    %w(iss sub nonce jti sid acr).all? do |claim|
      payload[claim].is_a?(String) && payload[claim].present?
    end
  end

  def valid_time_claims?(payload)
    %w(exp iat auth_time).all? { |claim| payload[claim].is_a?(Integer) }
  end

  def valid_amr?(payload)
    payload["amr"].is_a?(Array) && payload["amr"].present? &&
      payload["amr"].all? { |method| method.is_a?(String) && method.present? }
  end

  def lifetime_valid?(payload)
    now = Time.current.to_i
    max_lifetime = @fapi ? FAPI_MAX_LIFETIME_SECONDS : MAX_LIFETIME_SECONDS
    payload["exp"] > now && payload["iat"] <= now + CLOCK_SKEW_LEEWAY_SECONDS &&
      payload["exp"] > payload["iat"] && payload["exp"] - payload["iat"] <= max_lifetime
  end

  def authentication_time_valid?(payload)
    payload["auth_time"] <= Time.current.to_i + CLOCK_SKEW_LEEWAY_SECONDS &&
      payload["auth_time"] <= payload["iat"] + CLOCK_SKEW_LEEWAY_SECONDS
  end

  def secure_equal?(actual, expected)
    actual.bytesize == expected.bytesize && ActiveSupport::SecurityUtils.secure_compare(actual, expected)
  end

  def failure(error, detail: nil)
    Result.new(success: false, payload: nil, error:, detail:)
  end
end

# typed: false
# frozen_string_literal: true

require "jwt"

# Verifies Access-authored, one-purpose requests to Governance's credential authority.
class ClientAuthApiRequestVerifier
  Result =
    Data.define(:status, :claims, :reason) do
      def verified? = status == :verified

      def unavailable? = status == :unavailable
    end

  ALGORITHM = JitSecurityJwtJwk::ALGORITHM
  TOKEN_TYPE = "base-auth-api-request+jwt"
  TTL_SECONDS = 60
  FUTURE_SKEW_SECONDS = 30
  AUTHENTICATION_PROOF_MAX_AGE_SECONDS = 120
  MAX_CREDENTIAL_ID_BYTES = 1023
  MAX_PUBLIC_KEY_BYTES = 2048
  MAX_SIGN_COUNT = ClientPasskeySignCountPolicy::MAX_SIGN_COUNT
  OPERATIONS = {
    "credential_lookup" => %w(credential_id),
    "passkey_identity_lookup" => %w(identifier),
    "credential_commit" => %w(credential_id sub auth_time user_verified user_present sign_count),
    "email_authentication_lookup" => %w(email),
    "admission_account_status" => %w(sub),
    "step_up_account_status" => %w(sub),
    "step_up_email_choices" => %w(sub),
    "step_up_email_deliver" => %w(sub contact_ref transaction_ref otp_code),
    "step_up_totp_choices" => %w(sub),
    "step_up_totp_verify" => %w(sub credential_ref otp_code),
    "email_authentication_commit" => %w(email contact_ref prf),
    "secret_authentication" => %w(identifier secret authorization_ref ceremony_id),
    "social_authentication" => %w(mth piss idf paud prf),
    "settings_social_link_admission" => %w(attempt_ref),
    "settings_social_link_candidate" => %w(attempt_ref sub provider outcome),
    "first_method_admission" => %w(attempt_ref cer method),
    "first_email_candidate" => %w(attempt_ref cer sub email),
    "first_totp_candidate" => %w(attempt_ref cer sub totp_seed totp_at),
    "settings_totp_admission" => %w(attempt_ref cer),
    "settings_totp_candidate" => %w(attempt_ref cer sub totp_seed totp_at),
    "settings_email_admission" => %w(attempt_ref cer),
    "settings_email_candidate" => %w(attempt_ref cer sub email),
    "settings_telephone_admission" => %w(attempt_ref cer),
    "settings_telephone_candidate" => %w(attempt_ref cer sub telephone),
    "settings_passkey_admission" => %w(attempt_ref cer),
    "settings_passkey_candidate" => %w(attempt_ref sub cer cid cpk uh cnt uv be bs crd),
    "registration_start" => %w(mth idf bdt prf cer browser_digest),
    "registration_cancellation" => %w(reg sub mth cer browser_digest),
    "registration_credential" => %w(reg sub mth cer browser_digest cid cpk uh cal cnt uv be bs trn aag crd),
  }.freeze
  FORBIDDEN_HEADERS = %w(crit jku jwk x5u x5c zip).freeze
  JTI_FORMAT = /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i
  PUBLIC_ID_FORMAT = /\A[A-Za-z0-9_-]{21}\z/
  HEX_DIGEST_FORMAT = /\A[0-9a-f]{64}\z/
  CEREMONY_DIGEST_FORMAT = /\A[A-Za-z0-9_-]{43}\z/
  BASE64URL = /\A[A-Za-z0-9_-]+\z/

  ORG_OPERATIONS = %w(credential_lookup credential_commit step_up_account_status).freeze

  def initialize(token:, realm: :app, jwks_client: nil, now: Time.current)
    @token = token
    @realm = realm
    @operations, @issuer =
      case realm
      when :app then [OPERATIONS.keys, ClientRegistrationPeerValue.auth_origin]
      when :org
        [ORG_OPERATIONS, ClientRegistrationPeerValue.org_auth_origin]
      else raise ArgumentError, "unsupported credential authority realm"
      end
    @jwks_client = jwks_client || OidcOpJwksClient.for_jwks_uri("#{issuer}/.well-known/jwks.json")
    @now = now.to_i
  end

  public

  def call
    return invalid("missing") unless token.is_a?(String) && token.present? && token.ascii_only?

    unverified, header = JWT.decode(token, nil, false)
    return invalid("header") unless valid_header?(header)
    return invalid("issuer") unless unverified.is_a?(Hash) &&
      unverified["iss"] == issuer

    lookup = jwks_client.lookup(header.fetch("kid"))
    return Result.new(status: :unavailable, claims: nil, reason: lookup.reason) if lookup.unavailable?
    return invalid("kid") unless lookup.found?

    claims, = JWT.decode(token, lookup.key, true, decode_options)
    reason = invalid_claim_reason(claims)
    return invalid(reason) if reason

    Result.new(status: :verified, claims: claims.freeze, reason: nil)
  rescue JWT::DecodeError, OpenSSL::PKey::PKeyError, ArgumentError, TypeError
    invalid("decode")
  end

  private

  attr_reader :token, :jwks_client, :now, :issuer, :operations

  def valid_header?(header)
    header.is_a?(Hash) && header["alg"] == ALGORITHM && header["typ"] == TOKEN_TYPE &&
      header["kid"].is_a?(String) && header["kid"].present? &&
      (header.keys.map(&:to_s) & FORBIDDEN_HEADERS).empty?
  end

  def decode_options
    {
      algorithms: [ALGORITHM],
      required_claims: %w(iss aud iat exp jti request_id operation),
      verify_expiration: true,
      verify_not_before: false,
      verify_iat: false,
      verify_iss: true,
      iss: issuer,
      verify_aud: true,
      aud: ClientRegistrationPeerValue.base_origin,
      leeway: 0,
    }
  end

  def invalid_claim_reason(claims)
    return "claim_set" unless claims.is_a?(Hash) && operations.include?(claims["operation"])

    expected = %w(iss aud iat exp jti request_id operation) + OPERATIONS.fetch(claims.fetch("operation"))
    if claims["operation"] == "settings_social_link_candidate" && claims["outcome"] == "verified"
      expected += %w(provider_issuer provider_subject provider_audience)
    end
    return "claim_set" unless claims.keys.sort == expected.sort
    return "audience" unless claims["aud"] == ClientRegistrationPeerValue.base_origin
    return "lifetime" unless claims["iat"].is_a?(Integer) && claims["exp"].is_a?(Integer) &&
      claims["exp"] - claims["iat"] == TTL_SECONDS && claims["exp"] > now && claims["iat"] <= now + FUTURE_SKEW_SECONDS
    return "jti" unless JTI_FORMAT.match?(claims["jti"].to_s)
    return "request_id" unless JTI_FORMAT.match?(claims["request_id"].to_s)

    invalid_operation_claim_reason(claims)
  end

  def invalid_operation_claim_reason(claims)
    case claims.fetch("operation")
    when "admission_account_status", "step_up_totp_choices", "step_up_email_choices"
      "sub" unless PUBLIC_ID_FORMAT.match?(claims["sub"])
    when "step_up_account_status"
      format = (@realm == :org) ? Operator::PUBLIC_ID_FORMAT : PUBLIC_ID_FORMAT
      "sub" unless format.match?(claims["sub"])
    when "step_up_email_deliver", "step_up_totp_verify" then validate_step_up_otp(claims)
    when "credential_lookup" then validate_credential_id(claims.fetch("credential_id"))
    when "passkey_identity_lookup" then validate_passkey_identifier(claims.fetch("identifier"))
    when "credential_commit" then validate_credential_commit(claims)
    when "email_authentication_lookup", "email_authentication_commit" then validate_email_authentication(claims)
    when "secret_authentication" then validate_secret_authentication(claims)
    when "social_authentication" then validate_social_authentication(claims)
    when "settings_social_link_admission", "settings_social_link_candidate" then validate_settings_social_link(claims)
    when "first_method_admission", "first_email_candidate", "first_totp_candidate",
         "settings_totp_admission", "settings_totp_candidate",
         "settings_email_admission", "settings_email_candidate",
         "settings_telephone_admission", "settings_telephone_candidate"
      validate_enrollment_ceremony(claims)
    when "settings_passkey_admission", "settings_passkey_candidate" then validate_settings_passkey(claims)
    when "registration_start" then validate_registration_start(claims)
    when "registration_cancellation", "registration_credential" then validate_registration_proof(claims)
    else "operation"
    end
  end

  def validate_settings_social_link(claims)
    reference = claims["attempt_ref"]
    return "attempt" unless reference.is_a?(String) && CEREMONY_DIGEST_FORMAT.match?(reference)
    return if claims.fetch("operation") == "settings_social_link_admission"

    return "subject" unless claims["sub"].is_a?(String) && PUBLIC_ID_FORMAT.match?(claims["sub"])
    return "provider" unless ClientExternalIdentity::PROVIDERS.include?(claims["provider"])
    return "outcome" unless %w(verified cancelled refused).include?(claims["outcome"])
    return unless claims["outcome"] == "verified"

    unless ClientRegistrationSocialProof.from_claims(
      "mth" => claims["provider"], "piss" => claims["provider_issuer"], "idf" => claims["provider_subject"],
      "paud" => claims["provider_audience"], "prf" => claims["iat"],
    )
      "social_proof"
    end
  end

  def validate_first_method(claims)
    return "attempt" unless claims["attempt_ref"].is_a?(String) && CEREMONY_DIGEST_FORMAT.match?(claims["attempt_ref"])
    return "ceremony" unless claims["cer"].is_a?(String) && HEX_DIGEST_FORMAT.match?(claims["cer"])

    if claims["operation"] == "first_method_admission"
      return "method" unless %w(email totp).include?(claims["method"])

      return
    end
    return "subject" unless claims["sub"].is_a?(String) && PUBLIC_ID_FORMAT.match?(claims["sub"])

    return validate_first_totp_candidate(claims) unless claims["operation"] == "first_email_candidate"

    email = claims["email"]
    return "email" unless email.is_a?(String) && email.bytesize.between?(3, 254) &&
      IdentifierBlindIndex.normalize_email(email) == email

    nil
  end

  def validate_enrollment_ceremony(claims)
    operation = claims.fetch("operation")
    return validate_settings_totp(claims) if operation.start_with?("settings_totp_")
    return validate_settings_email(claims) if operation.start_with?("settings_email_")
    return validate_settings_telephone(claims) if operation.start_with?("settings_telephone_")

    validate_first_method(claims)
  end

  def validate_settings_email(claims)
    return "attempt" unless claims["attempt_ref"].is_a?(String) && CEREMONY_DIGEST_FORMAT.match?(claims["attempt_ref"])
    return "ceremony" unless claims["cer"].is_a?(String) && HEX_DIGEST_FORMAT.match?(claims["cer"])
    return if claims.fetch("operation") == "settings_email_admission"
    return "subject" unless claims["sub"].is_a?(String) && PUBLIC_ID_FORMAT.match?(claims["sub"])

    email = claims["email"]
    return "email" unless email.is_a?(String) && email.bytesize.between?(3, 254) &&
      IdentifierBlindIndex.normalize_email(email) == email

    nil
  end

  def validate_settings_telephone(claims)
    return "attempt" unless claims["attempt_ref"].is_a?(String) && CEREMONY_DIGEST_FORMAT.match?(claims["attempt_ref"])
    return "ceremony" unless claims["cer"].is_a?(String) && HEX_DIGEST_FORMAT.match?(claims["cer"])
    return if claims.fetch("operation") == "settings_telephone_admission"
    return "subject" unless claims["sub"].is_a?(String) && PUBLIC_ID_FORMAT.match?(claims["sub"])

    number = claims["telephone"]
    return "telephone" unless number.is_a?(String) && IdentifierBlindIndex.normalize_telephone(number) == number

    nil
  end

  def validate_settings_totp(claims)
    return "attempt" unless claims["attempt_ref"].is_a?(String) && CEREMONY_DIGEST_FORMAT.match?(claims["attempt_ref"])
    return "ceremony" unless claims["cer"].is_a?(String) && HEX_DIGEST_FORMAT.match?(claims["cer"])
    return if claims.fetch("operation") == "settings_totp_admission"
    return "subject" unless claims["sub"].is_a?(String) && PUBLIC_ID_FORMAT.match?(claims["sub"])

    validate_first_totp_candidate(claims)
  end

  def validate_first_totp_candidate(claims)
    return "seed" unless claims["totp_seed"].is_a?(String) && /\A[A-Z2-7]{32}\z/.match?(claims["totp_seed"])

    timestamp = claims["totp_at"]
    "proof_time" unless timestamp.is_a?(Integer) &&
      timestamp.between?(now - RpFirstMethodEnrollment::LIFETIME.to_i, now + FUTURE_SKEW_SECONDS) &&
      (timestamp % 30).zero?
  end

  def validate_settings_passkey(claims)
    return "attempt" unless CEREMONY_DIGEST_FORMAT.match?(claims["attempt_ref"].to_s)
    return "ceremony" unless HEX_DIGEST_FORMAT.match?(claims["cer"].to_s)
    return if claims.fetch("operation") == "settings_passkey_admission"

    return "subject" unless PUBLIC_ID_FORMAT.match?(claims["sub"].to_s)
    return "verification" unless claims["uv"] == true
    return "backup" unless [true, false].include?(claims["be"]) && [true, false].include?(claims["bs"])
    return "backup" if claims["bs"] && !claims["be"]
    return "sign_count" unless claims["cnt"].is_a?(Integer) && claims["cnt"].between?(0, MAX_SIGN_COUNT)

    credential_error(claims)
  end

  def validate_step_up_otp(claims)
    return "sub" unless PUBLIC_ID_FORMAT.match?(claims["sub"])

    required_refs =
      if claims.fetch("operation") == "step_up_email_deliver"
        %w(contact_ref transaction_ref)
      else
        %w(credential_ref)
      end
    invalid_ref = required_refs.find { |ref| !PUBLIC_ID_FORMAT.match?(claims[ref]) }
    return invalid_ref if invalid_ref

    "otp_code" unless /\A[0-9]{6}\z/.match?(claims["otp_code"])
  end

  def validate_credential_id(value)
    return "credential_id" unless base64url_within?(value, MAX_CREDENTIAL_ID_BYTES)

    nil
  end

  def validate_passkey_identifier(identifier)
    return "identifier" unless identifier.is_a?(String) && identifier.bytesize.between?(3, 254)
    return if IdentifierBlindIndex.normalize_email(identifier) == identifier ||
      IdentifierBlindIndex.normalize_telephone(identifier) == identifier

    "identifier"
  end

  def validate_credential_commit(claims)
    return "credential_id" unless base64url_within?(claims.fetch("credential_id"), MAX_CREDENTIAL_ID_BYTES)

    subject_format = (@realm == :org) ? Operator::PUBLIC_ID_FORMAT : PUBLIC_ID_FORMAT
    return "sub" unless subject_format.match?(claims.fetch("sub").to_s)
    return "auth_time" unless claims["auth_time"].is_a?(Integer) && claims["auth_time"] <= now + FUTURE_SKEW_SECONDS
    return "verification" unless claims["user_verified"] == true && claims["user_present"] == true
    return "sign_count" unless claims["sign_count"].is_a?(Integer) && claims["sign_count"].between?(0, MAX_SIGN_COUNT)

    nil
  end

  def validate_email_authentication(claims)
    email = claims.fetch("email")
    return "email" unless email.is_a?(String) && email.bytesize.between?(3, 254) &&
      IdentifierBlindIndex.normalize_email(email) == email
    return nil if claims["operation"] == "email_authentication_lookup"

    return "contact_ref" unless PUBLIC_ID_FORMAT.match?(claims.fetch("contact_ref").to_s)

    proved_at = claims.fetch("prf")
    return "proof_time" unless proved_at.is_a?(Integer) &&
      proved_at.between?(now - AUTHENTICATION_PROOF_MAX_AGE_SECONDS, claims.fetch("iat"))

    nil
  end

  def validate_secret_authentication(claims)
    identifier = claims.fetch("identifier")
    return "identifier" unless identifier.is_a?(String) && identifier.valid_encoding? &&
      identifier.bytesize.between?(1, 320) && identifier.exclude?("\0")
    return "secret" unless claims["secret"].is_a?(String) &&
      ClientSecretCredential::SECRET_FORMAT.match?(claims["secret"])
    return "authorization_ref" unless PUBLIC_ID_FORMAT.match?(claims["authorization_ref"].to_s)
    return "ceremony_id" unless claims["ceremony_id"].is_a?(Integer) &&
      claims["ceremony_id"].between?(1, 9_223_372_036_854_775_807)

    nil
  end

  def validate_social_authentication(claims)
    return "social_proof" unless ClientRegistrationSocialProof.from_claims(claims)
    return "proof_time" unless claims.fetch("prf").between?(
      now - AUTHENTICATION_PROOF_MAX_AGE_SECONDS,
      claims.fetch("iat"),
    )

    nil
  end

  def validate_registration_start(claims)
    return "method" unless claims["mth"] == "telephone"
    return "identifier" unless claims["idf"].is_a?(String) && claims["idf"].present? && claims["idf"].bytesize <= 255
    return "birthdate" unless claims["bdt"].is_a?(String) && claims["bdt"].match?(/\A\d{4}-\d{2}-\d{2}\z/)
    return "proof_time" unless claims["prf"].is_a?(Integer) && claims["prf"] <= claims["iat"] + FUTURE_SKEW_SECONDS
    return "ceremony" unless CEREMONY_DIGEST_FORMAT.match?(claims["cer"].to_s)
    return "browser" unless HEX_DIGEST_FORMAT.match?(claims["browser_digest"].to_s)

    nil
  end

  def validate_registration_proof(claims)
    error = registration_error(claims)
    return error if error || claims["operation"] == "registration_cancellation"

    credential_error(claims) || authenticator_metadata_error(claims)
  end

  def registration_error(claims)
    return "registration" unless PUBLIC_ID_FORMAT.match?(claims["reg"].to_s)
    return "method" unless claims["mth"] == "telephone"
    return "subject" unless claims["reg"] == claims["sub"]
    return "ceremony" unless CEREMONY_DIGEST_FORMAT.match?(claims["cer"].to_s)
    return "browser" unless HEX_DIGEST_FORMAT.match?(claims["browser_digest"].to_s)

    nil
  end

  def credential_error(claims)
    return "credential_id" unless base64url_within?(claims["cid"], MAX_CREDENTIAL_ID_BYTES)
    return "public_key" unless base64url_within?(claims["cpk"], MAX_PUBLIC_KEY_BYTES)
    return "user_handle" unless base64url_within?(claims["uh"], 64)
    return "credential_record" unless claims["crd"].is_a?(String) && claims["crd"].bytesize.between?(1, 16_384)

    nil
  end

  def authenticator_metadata_error(claims)
    return "authenticator_attachment" unless claims["cal"].is_a?(Integer)
    return "sign_count" unless claims["cnt"].is_a?(Integer) && claims["cnt"] >= 0
    return "user_verification" unless claims["uv"] == true
    return "backup_flags" unless [true, false].include?(claims["be"]) && [true, false].include?(claims["bs"])
    return "transports" unless claims["trn"].is_a?(Array) && claims["trn"].size <= 8 &&
      claims["trn"].all? { |transport| transport.is_a?(String) && transport.present? && transport.bytesize <= 16 }
    return "aaguid" unless claims["aag"].is_a?(String) && claims["aag"].match?(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)

    nil
  end

  def base64url_within?(value, max_bytes)
    return false unless value.is_a?(String) && value.match?(BASE64URL)

    Base64.urlsafe_decode64(value).bytesize.between?(1, max_bytes)
  rescue ArgumentError
    false
  end

  def invalid(reason)
    Result.new(status: :invalid, claims: nil, reason: reason)
  end
end

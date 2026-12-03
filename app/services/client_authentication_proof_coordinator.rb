# typed: false
# frozen_string_literal: true

# Verifies an Access request, applies the matching Governance-owned proof transition, and signs one
# reply for the exact request. HTTP parsing and status rendering remain in the controller.
class ClientAuthenticationProofCoordinator
  Result =
    Data.define(:status, :response_jwt, :reason) do
      def verified? = status == :verified

      def unavailable? = status == :unavailable
    end

  public

  def self.call!(token:)
    new(token:).call!
  end
  public_class_method :call!

  def initialize(token:)
    @token = token
  end

  public

  def call!
    realm = request_realm
    return failure(:invalid, "issuer") unless realm

    request = ClientAuthApiRequestVerifier.new(token:, realm:).call
    return failure(request.status, request.reason) unless request.verified?

    claims = request.claims
    return org_response(claims) if realm == :org
    if %w(
      first_method_admission first_email_candidate first_totp_candidate
      settings_totp_admission settings_totp_candidate
      settings_email_admission settings_email_candidate
      settings_telephone_admission settings_telephone_candidate
    ).include?(claims.fetch("operation"))
      return first_method_response(claims)
    end

    if %w(settings_passkey_admission settings_passkey_candidate).include?(claims.fetch("operation"))
      return settings_passkey_response(claims)
    end

    if %w(settings_social_link_admission settings_social_link_candidate).include?(claims.fetch("operation"))
      return settings_social_link_response(claims)
    end

    if claims.fetch("operation") == "registration_start" && !FeatureFlags.enabled?(:app_registration_available)
      return failure(:unavailable, "registration_disabled")
    end

    record_status = validate_credential_record(claims)
    unless record_status.fetch(:status) == :verified
      return failure(record_status.fetch(:status), record_status.fetch(:reason))
    end

    result = ClientAuthenticationProofCommitter.call!(claims:)
    response_jwt = ClientAuthApiResponseCodec.encode(
      operation: claims.fetch("operation"), request_id: claims.fetch("request_id"),
      issuer: ClientRegistrationPeerValue.base_origin,
      audience: ClientRegistrationPeerValue.auth_origin,
      result: result.status,
      attributes: response_attributes(claims.fetch("operation"), result),
    )
    Result.new(status: :verified, response_jwt:, reason: nil)
  end

  private

  attr_reader :token

  def request_realm
    claims, = JWT.decode(token, nil, false)
    return unless claims.is_a?(Hash)

    case claims["iss"]
    when ClientRegistrationPeerValue.auth_origin then :app
    when ClientRegistrationPeerValue.org_auth_origin then :org
    end
  rescue JWT::DecodeError, ArgumentError, TypeError
    nil
  end

  def first_method_response(claims)
    operation = claims.fetch("operation")
    attributes = RpFirstMethodEnrollment.exchange(claims:)
    return failure(:invalid, "first_method_refused") unless attributes

    response_jwt = ClientAuthApiResponseCodec.encode(
      operation:, request_id: claims.fetch("request_id"),
      issuer: ClientRegistrationPeerValue.base_origin, audience: ClientRegistrationPeerValue.auth_origin,
      result: operation.end_with?("_admission") ? "admitted" : "candidate_received", attributes:,
    )
    Result.new(status: :verified, response_jwt:, reason: nil)
  end

  def settings_social_link_response(claims)
    result = RpSocialLinkExchangeOperation.call(claims:)
    return failure(:invalid, "settings_social_link_refused") unless result

    response_jwt = ClientAuthApiResponseCodec.encode(
      operation: claims.fetch("operation"), request_id: claims.fetch("request_id"),
      issuer: ClientRegistrationPeerValue.base_origin, audience: ClientRegistrationPeerValue.auth_origin,
      result: result.status, attributes: result.attributes,
    )
    Result.new(status: :verified, response_jwt:, reason: nil)
  end

  def settings_passkey_response(claims)
    operation = claims.fetch("operation")
    reference = claims.fetch("attempt_ref")
    ceremony_digest = claims.fetch("cer")
    if operation == "settings_passkey_admission"
      admission = RpPasskeyEnrollmentAdmitter.call(reference:, ceremony_digest:)
      return failure(:invalid, "settings_passkey_admission_refused") unless admission

      result = "admitted"
      attributes = {
        "sub" => admission.client_ref,
        "user_handle" => admission.user_handle,
        "excluded_credentials" => admission.excluded_credentials,
        "deadline" => admission.expires_at.to_i,
      }
    else
      candidate = RpPasskeyEnrollmentCandidateReceiver.call(
        reference:, ceremony_digest:, client_ref: claims.fetch("sub"), credential: claims,
      )
      return failure(:invalid, "settings_passkey_candidate_refused") unless candidate

      result = "candidate_received"
      attributes = { "result_ref" => candidate.reference }
    end

    response_jwt = ClientAuthApiResponseCodec.encode(
      operation:, request_id: claims.fetch("request_id"), issuer: ClientRegistrationPeerValue.base_origin,
      audience: ClientRegistrationPeerValue.auth_origin, result:, attributes:,
    )
    Result.new(status: :verified, response_jwt:, reason: nil)
  rescue RpPasskeyEnrollmentCandidateReceiver::VerificationUnavailable
    failure(:unavailable, "settings_passkey_credential_record_key")
  end

  def org_response(claims)
    result = OperatorAuthenticationProofCommitter.call!(claims:)
    response_jwt = ClientAuthApiResponseCodec.encode(
      operation: claims.fetch("operation"), request_id: claims.fetch("request_id"),
      issuer: ClientRegistrationPeerValue.base_origin, audience: ClientRegistrationPeerValue.org_auth_origin,
      result: result.status, attributes: result.attributes,
    )
    Result.new(status: :verified, response_jwt:, reason: nil)
  end

  def validate_credential_record(claims)
    return { status: :verified, reason: nil } unless claims.fetch("operation") == "registration_credential"

    result = ClientAuthCredentialRecordVerifier.new(token: claims.fetch("crd")).call
    return { status: result.status, reason: result.reason } unless result.verified?
    return { status: :invalid, reason: "credential_record_binding" } unless record_matches?(result.claims, claims)

    { status: :verified, reason: nil }
  end

  def record_matches?(record, claims)
    record.fetch("sub") == claims.fetch("sub") &&
      record.fetch("realm") == "app" &&
      record.fetch("credential_id") == claims.fetch("cid") &&
      record.fetch("public_key") == claims.fetch("cpk") &&
      record.fetch("user_handle") == claims.fetch("uh") &&
      record.fetch("sign_count") == claims.fetch("cnt") &&
      record.fetch("backup_eligible") == claims.fetch("be") &&
      record.fetch("version") == 1
  end

  def response_attributes(operation, result)
    case [operation, result.status]
    when ["credential_lookup", "credential"]
      {
        "sub" => result.client_public_id,
        "credential_record" => result.credential_record,
        "sign_count" => result.sign_count,
      }
    when ["passkey_identity_lookup", "resolved"]
      { "sub" => result.client_public_id }
    when ["email_authentication_lookup", "deliverable"]
      { "contact_ref" => result.contact_ref }
    when ["step_up_totp_choices", "available"], ["step_up_email_choices", "available"]
      { "sub" => result.client_public_id, "choices" => result.choices }
    when ["step_up_totp_verify", "verified"]
      {
        "sub" => result.client_public_id,
        "credential_ref" => result.credential_ref,
        "authentication_epoch" => result.authentication_epoch,
      }
    when ["step_up_account_status", "verified"]
      {
        "sub" => result.client_public_id,
        "authentication_epoch" => result.authentication_epoch,
        "security_mode_id" => result.security_mode_id,
        "available_methods" => result.available_methods,
      }
    when ["credential_commit",
          "verified",], ["social_authentication", "verified"], ["email_authentication_commit", "verified"],
         ["secret_authentication", "verified"], ["admission_account_status", "verified"]
      {
        "sub" => result.client_public_id,
        "authentication_epoch" => result.authentication_epoch,
      }
    when ["registration_start", "started"]
      {
        "sub" => result.client_public_id,
        "registration_id" => result.registration_id,
        "user_handle" => result.user_handle,
        "deadline" => result.deadline,
      }
    when ["registration_start", "completed"], ["registration_credential", "completed"]
      completed_registration_attributes(operation, result)
    else
      {}
    end
  end

  def completed_registration_attributes(operation, result)
    attributes = { "sub" => result.client_public_id, "registration_id" => result.registration_id }
    attributes["authentication_epoch"] = result.authentication_epoch if operation == "registration_credential"
    attributes
  end

  def failure(status, reason)
    Result.new(status:, response_jwt: nil, reason:)
  end
end

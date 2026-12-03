# typed: false
# frozen_string_literal: true

module ClientAuthApiResponseCodec
  module_function

  TOKEN_TYPE = "base-auth-api-response+jwt"
  TTL_SECONDS = 60
  RESULT_ATTRIBUTES = {
    ["credential_lookup", "credential"] => %w(sub credential_record sign_count),
    ["passkey_identity_lookup", "resolved"] => %w(sub),
    ["step_up_email_choices", "available"] => %w(choices sub),
    ["step_up_totp_choices", "available"] => %w(choices sub),
    ["step_up_totp_verify", "verified"] => %w(authentication_epoch credential_ref sub),
    ["step_up_account_status", "verified"] => %w(authentication_epoch available_methods security_mode_id sub),
    ["admission_account_status", "verified"] => %w(authentication_epoch sub),
    ["credential_commit", "verified"] => %w(authentication_epoch sub),
    ["email_authentication_lookup", "deliverable"] => %w(contact_ref),
    ["email_authentication_commit", "verified"] => %w(authentication_epoch sub),
    ["secret_authentication", "verified"] => %w(authentication_epoch sub),
    ["social_authentication", "verified"] => %w(authentication_epoch sub),
    ["settings_social_link_admission", "admitted"] => %w(sub provider expires_at flow),
    ["settings_social_link_candidate", "candidate_received"] => %w(flow result_ref),
    ["settings_social_link_candidate", "cancelled"] => %w(flow),
    ["settings_social_link_candidate", "refused"] => %w(flow),
    ["settings_passkey_admission", "admitted"] => %w(sub user_handle excluded_credentials deadline),
    ["first_method_admission", "admitted"] => %w(sub deadline),
    ["settings_totp_admission", "admitted"] => %w(sub deadline),
    ["settings_email_admission", "admitted"] => %w(sub deadline),
    ["settings_telephone_admission", "admitted"] => %w(sub deadline),
    ["first_email_candidate", "candidate_received"] => %w(result_ref),
    ["first_totp_candidate", "candidate_received"] => %w(result_ref),
    ["settings_totp_candidate", "candidate_received"] => %w(result_ref),
    ["settings_email_candidate", "candidate_received"] => %w(result_ref),
    ["settings_telephone_candidate", "candidate_received"] => %w(result_ref),
    ["settings_passkey_candidate", "candidate_received"] => %w(result_ref),
    ["registration_start", "started"] => %w(sub registration_id user_handle deadline),
    ["registration_start", "completed"] => %w(sub registration_id),
    ["registration_credential", "completed"] => %w(authentication_epoch sub registration_id),
  }.freeze

  def encode(operation:, request_id:, issuer:, audience:, result:, attributes: {}, now: Time.current)
    expected_attributes = RESULT_ATTRIBUTES.fetch([operation.to_s, result.to_s], [])
    if operation == "step_up_account_status" && result == "verified" &&
        audience == ClientRegistrationPeerValue.org_auth_origin
      expected_attributes = %w(security_mode_id sub)
    end
    normalized_attributes = attributes.stringify_keys
    raise ArgumentError, "authentication API response attributes do not match the result" unless
      normalized_attributes.keys.sort == expected_attributes.sort

    payload = {
      "iss" => issuer,
      "aud" => audience,
      "iat" => now.to_i,
      "exp" => now.to_i + TTL_SECONDS,
      "jti" => SecureRandom.uuid,
      "request_id" => request_id,
      "operation" => operation,
      "result" => result,
    }.merge(normalized_attributes)
    JitSecurityJwtKeyring.encode(
      payload, typ: TOKEN_TYPE, issuer_id: JitSecurityJwtRegistry.surface("BASE_APP").id,
    )
  end
end

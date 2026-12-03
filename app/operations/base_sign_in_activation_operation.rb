# typed: false
# frozen_string_literal: true

class BaseSignInActivationOperation
  MATCHED_CLAIMS = %w(sub sid acr amr auth_time authentication_epoch).freeze

  def initialize(origin:, realm:, visa:)
    @origin = origin
    @realm = realm
    @visa = visa
  end

  public

  def call(completion:, attempt:, sender:)
    started_at = Time.current
    response = @visa.activate_reservation(
      reservation: completion.reservation_public_id, completion: completion.public_id, revision: 0, sender:,
    )
    if response["outcome"] == "cancelled" && response["reservation"] == completion.reservation_public_id &&
        response["completion"] == completion.public_id
      return :cancelled
    end

    evidence = BaseSignInActivationVerifier.new(
      origin: @origin, client_id: attempt.client_id, completion:, sender:,
    ).call(response)
    return unless evidence

    id_token = response["id_token"]
    return unless id_token.is_a?(String) && id_token.bytesize.between?(1, BaseSignInActivationVerifier::MAX_BYTES)

    verification = OidcOpIdTokenVerifier.new(
      id_token:, client_id: attempt.client_id, realm: @realm, issuer: @origin.origin,
      expected_nonce: attempt.nonce, jwks_client: OidcOpJwksClient.for_jwks_uri(@origin.jwks_uri), fapi: true,
    ).call
    return unless verification.success? && matching_authentication?(verification.payload, evidence)

    BaseFapiLoginExchangeOperation::Result.new(
      outcome: :verified, attempt_id: attempt.id, claims: verification.payload, id_token:,
      refresh_credential: @visa.activation_refresh_credential(response, started_at:),
    )
  end

  private

  def matching_authentication?(claims, evidence)
    MATCHED_CLAIMS.all? { |key| claims[key] == evidence[key] }
  end
end

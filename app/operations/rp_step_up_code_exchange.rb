# frozen_string_literal: true

# Verifies the OP ID Token using the same FAPI profile as Base sign-in.
class RpStepUpCodeExchange
  Result = Data.define(:verification, :refresh_credential)

  class << self
    public

    def call(cell:, state:, code:)
      entry = RpStepUpCellRegistry.fetch(cell)
      origin = Oidc::AcmeServiceOrigin.from(state.issuer, default_scheme: "https")
      realm = (entry.resource_type == "client") ? :app : :org
      visa = BaseFapiVisaClient.new(origin:, realm:)
      verifier, sender =
        StepUpPkceVerifierCipherAdapter.exchange_credentials(ciphertext: state.pkce_verifier_ciphertext)
      redemption = visa.redeem(
        code:, redirect_uri: entry.callback_uri, verifier:, sender:, step_up: true,
      )
      verification = OidcOpIdTokenVerifier.new(
        id_token: redemption.id_token, client_id: cell.client_id, realm: cell.realm,
        issuer: origin.origin, expected_nonce_digest: state.nonce_digest,
        jwks_client: OidcOpJwksClient.for_jwks_uri(origin.jwks_uri), fapi: true, step_up: true,
      ).call
      Result.new(verification:, refresh_credential: redemption.refresh_credential)
    end
  end
end

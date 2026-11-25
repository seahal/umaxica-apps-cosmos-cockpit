# frozen_string_literal: true

# Protects the short-lived PKCE verifier while an RP authorization code is pending.
class StepUpPkceVerifierCipherAdapter
  PURPOSE = "op_mediated_step_up_pkce_verifier"
  DESTROYED_PAYLOAD = { "verifier_state" => "destroyed" }.freeze

  class InvalidCiphertext < StandardError; end

  class << self
    public

    def encrypt(verifier:, sender: nil)
      raise ArgumentError, "PKCE verifier is invalid" unless valid_verifier?(verifier)

      payload = { "verifier" => verifier }
      if sender
        payload["sender_key_version"] = sender.version
        payload["sender_thumbprint"] = sender.thumbprint
      end
      encryptor.encrypt_and_sign(payload, purpose: PURPOSE)
    end

    def decrypt(ciphertext:)
      decrypt_payload(ciphertext).fetch("verifier")
    end

    def exchange_credentials(ciphertext:)
      payload = decrypt_payload(ciphertext)
      version = payload["sender_key_version"]
      thumbprint = payload["sender_thumbprint"]
      unless version.is_a?(String) && version.present? && BaseFapiVisaClient::NONCE.match?(thumbprint)
        raise InvalidCiphertext, "PKCE ciphertext has no sender binding"
      end

      [payload.fetch("verifier"), BaseFapiVisaClient::Sender.new(version:, thumbprint:)]
    end

    def destroyed_ciphertext
      encryptor.encrypt_and_sign(DESTROYED_PAYLOAD, purpose: PURPOSE)
    end

    private

    def decrypt_payload(ciphertext)
      payload = encryptor.decrypt_and_verify(ciphertext, purpose: PURPOSE)
      return payload if payload.is_a?(Hash) && valid_verifier?(payload["verifier"])

      raise InvalidCiphertext, "PKCE verifier ciphertext has no active verifier"
    rescue ActiveSupport::MessageEncryptor::InvalidMessage => e
      raise InvalidCiphertext, "PKCE verifier ciphertext is invalid", cause: e
    end

    def valid_verifier?(verifier)
      OidcPkce.verify(
        code_verifier: verifier,
        code_challenge: OidcPkce.challenge_for(verifier),
      )
    end

    def encryptor
      key = Rails.application.key_generator.generate_key(
        PURPOSE, ActiveSupport::MessageEncryptor.key_len("aes-256-gcm"),
      )
      ActiveSupport::MessageEncryptor.new(key, cipher: "aes-256-gcm", serializer: JSON)
    end
  end
end

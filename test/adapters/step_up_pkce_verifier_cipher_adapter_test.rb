# frozen_string_literal: true

require "test_helper"

class StepUpPkceVerifierCipherAdapterTest < ActiveSupport::TestCase
  self.fixture_table_names = []
  test "exchange restores the sender bound to the verifier at PAR issuance" do
    verifier = SecureRandom.urlsafe_base64(32)
    sender = BaseFapiVisaClient::Sender.new(version: "previous-key", thumbprint: "a" * 43)
    ciphertext = StepUpPkceVerifierCipherAdapter.encrypt(verifier:, sender:)

    assert_equal [verifier, sender], StepUpPkceVerifierCipherAdapter.exchange_credentials(ciphertext:)

    unbound = StepUpPkceVerifierCipherAdapter.encrypt(verifier:)
    assert_raises(StepUpPkceVerifierCipherAdapter::InvalidCiphertext) do
      StepUpPkceVerifierCipherAdapter.exchange_credentials(ciphertext: unbound)
    end
  end

  test "encrypt and decrypt round-trip a valid PKCE verifier without storing it in plaintext" do
    verifier = "a" * 43

    ciphertext = StepUpPkceVerifierCipherAdapter.encrypt(verifier:)

    assert_equal verifier, StepUpPkceVerifierCipherAdapter.decrypt(ciphertext:)
    assert_not_includes ciphertext, verifier
  end

  test "rejects missing empty malformed and out-of-range verifiers" do
    [nil, "", "a" * 42, "a" * 129, ("a" * 42) + "%"].each do |verifier|
      assert_raises(ArgumentError) { StepUpPkceVerifierCipherAdapter.encrypt(verifier:) }
    end
  end

  test "rejects tampered ciphertext and the destroyed-verifier sentinel" do
    ciphertext = StepUpPkceVerifierCipherAdapter.encrypt(verifier: "b" * 43)
    tampered = ciphertext.sub(/\A./) { |first| (first == "x") ? "y" : "x" }

    assert_raises(StepUpPkceVerifierCipherAdapter::InvalidCiphertext) do
      StepUpPkceVerifierCipherAdapter.decrypt(ciphertext: tampered)
    end
    assert_raises(StepUpPkceVerifierCipherAdapter::InvalidCiphertext) do
      StepUpPkceVerifierCipherAdapter.decrypt(ciphertext: StepUpPkceVerifierCipherAdapter.destroyed_ciphertext)
    end
  end
end

# frozen_string_literal: true

require "test_helper"

class SocialLinkHandoffEnvelopeTest < ActiveSupport::TestCase
  test "only the recipient can open the authenticated social link envelope" do
    recipient = OpenSSL::PKey::RSA.generate(3072)
    other = OpenSSL::PKey::RSA.generate(3072)
    payload = "a signed social link handoff"
    envelope = SocialLinkHandoffEnvelopeValue.seal(payload, recipient: recipient.public_key)
    header, key, nonce, ciphertext, tag = envelope.split(".")
    first = ciphertext.start_with?("A") ? "B" : "A"
    tampered = [header, key, nonce, first + ciphertext[1..], tag].join(".")

    assert_equal payload, SocialLinkHandoffEnvelopeValue.open(envelope, recipient:)
    assert_not_includes envelope, payload
    assert_raises(SocialLinkHandoffEnvelopeValue::Invalid) do
      SocialLinkHandoffEnvelopeValue.open(envelope, recipient: other)
    end
    assert_raises(SocialLinkHandoffEnvelopeValue::Invalid) do
      SocialLinkHandoffEnvelopeValue.open(tampered, recipient:)
    end
  end
end

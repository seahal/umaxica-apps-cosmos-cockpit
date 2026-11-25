# typed: false
# frozen_string_literal: true

require "test_helper"

class RpLoginAttemptTest < ActiveSupport::TestCase
  test "stores the verifier encrypted and decrypts it for the owning attempt" do
    verifier = SecureRandom.urlsafe_base64(32, padding: false)
    attempt = RpLoginAttempt.create!(attributes(verifier:))
    raw = RpBaseAppRecord.connection.select_value(
      "SELECT verifier FROM rp_login_attempts WHERE id = #{RpBaseAppRecord.connection.quote(attempt.id)}",
    )

    assert_not_includes raw, verifier
    assert_equal verifier, attempt.reload.verifier
  end

  test "allows only one pending or exchanging attempt per handle and client" do
    handle_digest = SecureRandom.random_bytes(32)
    RpLoginAttempt.create!(attributes(handle_digest:))

    assert_raises(ActiveRecord::RecordNotUnique) do
      RpLoginAttempt.create!(attributes(handle_digest:))
    end

    assert RpLoginAttempt.create!(attributes(handle_digest:, status: "failed"))
  end

  test "requires state digests to be unique across attempts" do
    state_digest = SecureRandom.random_bytes(32)
    RpLoginAttempt.create!(attributes(state_digest:))

    assert_raises(ActiveRecord::RecordNotUnique) do
      RpLoginAttempt.create!(attributes(state_digest:))
    end
  end

  private

  def attributes(overrides = {})
    now = Time.current
    {
      handle_digest: SecureRandom.random_bytes(32),
      state_digest: SecureRandom.random_bytes(32),
      client_id: "base-app-ww",
      issuer: "https://visa.umaxica.app",
      nonce: SecureRandom.urlsafe_base64(32, padding: false),
      verifier: SecureRandom.urlsafe_base64(32, padding: false),
      sender_key_version: "development-key-1",
      dpop_jkt: SecureRandom.urlsafe_base64(32, padding: false),
      return_path: "/dashboard",
      status: "pending",
      expires_at: now + 30.minutes,
    }.merge(overrides)
  end
end

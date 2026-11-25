# frozen_string_literal: true

require "test_helper"
require "timeout"

class SecretAuthenticationConsumptionTest < ActiveSupport::TestCase
  self.use_transactional_tests = false
  self.fixture_table_names = %w(client_statuses client_visibilities client_security_modes client_email_statuses)

  test "two admitted authorizations consuming one Secret commit exactly one result and audit" do
    previous_cutoff = ENV["APP_SECRET_SIGN_IN_REISSUE_CUTOFF"]
    now = Client.database_now
    ENV["APP_SECRET_SIGN_IN_REISSUE_CUTOFF"] = (now - 1.minute).iso8601
    client = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    email = "fixture-#{SecureRandom.hex(8)}@example.test"
    contact = ClientEmail.create!(
      user: client, address: email, user_email_status_id: ClientEmailStatus::VERIFIED, binding_finalized_at: now,
    )
    issuance = ClientSecretIssuance.create!(
      client:, origin_operation_id: SecureRandom.uuid, origin: "manual", attempt_number: 1,
      browser_session_ref: PublicId.generate, planned_count: 1, expires_at: now + 10.minutes,
      presented_at: now, confirmed_at: now, created_at: now, updated_at: now,
    )
    secret = SecureRandom.base58(32)
    credential = ClientSecretCredential.create!(
      client:, issuance:, name: "Concurrent test", password: secret, confirmed_at: now, created_at: now,
    )

    ready = Queue.new
    start = Queue.new
    requests = 2.times.map do |index|
      {
        "operation" => "secret_authentication", "identifier" => email, "secret" => secret,
        "authorization_ref" => PublicId.generate, "ceremony_id" => index + 1,
        "request_id" => SecureRandom.uuid, "jti" => SecureRandom.uuid, "exp" => now.to_i + 60,
      }
    end
    threads = requests.map do |claims|
      Thread.new do
        AppZenithRecord.connection_pool.with_connection(prevent_permanent_checkout: true) do |connection|
          ready << connection.select_value("SELECT pg_backend_pid()")
          start.pop
          ClientAuthenticationProofCommitter.call!(claims:).status
        end
      end
    end

    backends = 2.times.map { Timeout.timeout(10) { ready.pop } }
    assert_equal 2, backends.uniq.size

    2.times { start << true }

    assert_equal({ "verified" => 1, "not_active" => 1 }, threads.map { |worker| worker.value }.tally)
    assert credential.reload.consumed_at
    assert_equal %w(secret.claimed secret.consumed secret.discarded),
                 ClientSecretAuditOutbox.where(credential_ref: credential.public_id).order(:event_name).pluck(:event_name)
  ensure
    threads&.size&.times { start << true }
    threads&.each(&:join)
    if requests
      digests = requests.map { |claims| Digest::SHA256.hexdigest(claims.fetch("jti")) }
      ClientAuthenticationProofReceipt.where(jti_digest: digests).delete_all
    end
    if credential
      ClientSecretAuditOutbox.where(credential_ref: credential.public_id).delete_all
      ClientSecretCredential.where(id: credential.id).delete_all
    end
    ClientSecretIssuance.where(id: issuance.id).delete_all if issuance
    ClientEmail.where(id: contact.id).delete_all if contact
    Client.where(id: client.id).delete_all if client
    ENV["APP_SECRET_SIGN_IN_REISSUE_CUTOFF"] = previous_cutoff
  end
end

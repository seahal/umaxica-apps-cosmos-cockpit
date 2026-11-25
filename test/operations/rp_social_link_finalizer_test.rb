# frozen_string_literal: true

require "test_helper"

class RpSocialLinkFinalizerTest < ActiveSupport::TestCase
  self.use_transactional_tests = false
  self.fixture_table_names = []

  test "browser-bound completion commits one binding and reconciles an RP acknowledgement failure" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    cell = RpCellBinding.fetch("rp_base_app")
    now = RpBaseAppRecord.database_now
    rp_session = seed_rp_cell_session(
      cell:, issuer: rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id)),
      subject: actor.public_id, sid: SecureRandom.uuid, absolute_expires_at: now + 1.hour,
    )
    anchor = RpBaseAppOpSessionBinding.find(rp_session.op_session_binding_id)
    identity_binding = RpBaseAppIdentityBinding.find(anchor.identity_binding_id)
    browser_binding = SecureRandom.urlsafe_base64(32)
    reference = SecureRandom.urlsafe_base64(32)
    attempt = RpSocialLinkAttempt.create!(
      rp_session:, public_id: PublicId.generate, provider: "google", state: "issued",
      expires_at: now + 10.minutes,
      browser_binding_digest: RpSocialLinkReferencesValue.browser_digest(browser_binding),
      attempt_ref_digest: Digest::SHA256.digest(reference),
    )
    admission = { "operation" => "settings_social_link_admission", "attempt_ref" => reference, "exp" => now.to_i + 60 }
    candidate = admission.merge(
      "operation" => "settings_social_link_candidate", "sub" => actor.public_id,
      "provider" => "google", "outcome" => "verified",
      "provider_issuer" => "https://accounts.google.com", "provider_subject" => actor.public_id,
      "provider_audience" => "test.apps.googleusercontent.com",
    )
    RpSocialLinkExchangeOperation.call(claims: admission)
    result = RpSocialLinkExchangeOperation.call(claims: candidate)
    args = {
      actor:,
      rp_session:,
      browser_binding:,
      flow_id: attempt.public_id,
      flow_version: 2,
      result_ref: result.attributes.fetch(:result_ref),
    }

    assert_equal :refused, RpSocialLinkFinalizer.call(**args, browser_binding: SecureRandom.urlsafe_base64(32)).status
    assert_equal :refused, RpSocialLinkFinalizer.call(**args, result_ref: SecureRandom.urlsafe_base64(32)).status
    assert_not actor.client_external_identities.exists?

    # Interrupt only the RP acknowledgement operation. The principal write still commits.
    subscriber =
      ActiveSupport::Notifications.subscribe("sql.active_record") do |_name, _start, _finish, _id, payload|
        next unless payload[:sql].start_with?('UPDATE "rp_social_link_attempts"')

        raise ActiveRecord::ConnectionNotEstablished, "synthetic RP acknowledgement failure"
      end
    begin
      assert_raises(ActiveRecord::ConnectionNotEstablished) { RpSocialLinkFinalizer.call(**args) }
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    assert_equal "candidate_received", attempt.reload.state
    assert_equal 1, actor.client_external_identities.count
    assert_equal :completed, RpSocialLinkFinalizer.call(**args).status
    assert_equal :completed, RpSocialLinkFinalizer.call(**args).status
    assert_equal "completed", attempt.reload.state
    assert_equal 1, actor.client_external_identities.count
    assert_equal ["linked"], ClientSocialAuditOutbox.where(operation_ref: attempt.public_id).pluck(:event_name)
  ensure
    if actor
      ClientSocialAuditOutbox.where(owner_ref: actor.public_id).delete_all
      ClientExternalIdentity.where(client_id: actor.id).delete_all
      Client.where(id: actor.id).delete_all
    end
    RpBaseAppSession.where(id: rp_session.id).delete_all if rp_session
    RpBaseAppOpSessionBinding.where(id: anchor.id).delete_all if anchor
    if identity_binding
      RpBaseAppIdentityBinding.where(id: identity_binding.id).delete_all
      RpBaseAppPrincipal.where(id: identity_binding.principal_id).delete_all
    end
  end

  test "independent connections confirm a fresh attempt once" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    cell = RpCellBinding.fetch("rp_base_app")
    now = RpBaseAppRecord.database_now
    session = seed_rp_cell_session(
      cell:, issuer: rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id)),
      subject: OidcSubject.for(actor), sid: SecureRandom.uuid, absolute_expires_at: now + 1.hour,
    )
    anchor = RpBaseAppOpSessionBinding.find(session.op_session_binding_id)
    identity = RpBaseAppIdentityBinding.find(anchor.identity_binding_id)
    browser_binding = SecureRandom.urlsafe_base64(32)
    reference = SecureRandom.urlsafe_base64(32)
    attempt = RpSocialLinkAttempt.create!(
      rp_session: session, public_id: PublicId.generate, provider: "apple", state: "issued",
      expires_at: now + 10.minutes, browser_binding_digest: RpSocialLinkReferencesValue.browser_digest(browser_binding),
      attempt_ref_digest: Digest::SHA256.digest(reference),
    )
    candidate = submit_apple_candidate(actor, reference, now)
    result_ref = candidate.attributes.fetch(:result_ref)
    queue = Queue.new
    released = Queue.new
    ActiveRecord::Base.connection_handler.clear_active_connections!
    workers =
      Array.new(2) do
        Thread.new do
          AppZenithRecord.connection_pool.with_connection do |principal_connection|
            RpBaseAppRecord.connection_pool.with_connection do |rp_connection|
              queue << [principal_connection.raw_connection.backend_pid, rp_connection.raw_connection.backend_pid]
              released.pop
              RpSocialLinkFinalizer.call(
                actor: Client.find(actor.id), rp_session: RpBaseAppSession.find(session.id), browser_binding:,
                flow_id: attempt.public_id, flow_version: 2, result_ref:,
              ).status
            end
          end
        end
      end
    connections = Timeout.timeout(10) { Array.new(2) { queue.pop } }
    actor.with_lock do
      2.times { released << true }
      wait_for_client_lock(connections.map(&:first))
    end
    outcomes = Timeout.timeout(10) { workers.map(&:value) }

    assert_equal [2, 2], connections.transpose.map { |pool| pool.uniq.size }
    assert_equal %i(completed completed), outcomes
    assert_equal "completed", attempt.reload.state
    assert_equal ["apple"], ClientExternalIdentity.where(client_id: actor.id).pluck(:provider)
    assert_equal ["linked"], ClientSocialAuditOutbox.where(operation_ref: attempt.public_id).pluck(:event_name)
  ensure
    workers&.each { |worker| released << true if worker.alive? }
    workers&.each { |worker| worker.join(10) }
    if actor
      ClientSocialAuditOutbox.where(owner_ref: actor.public_id).delete_all
      ClientExternalIdentity.where(client_id: actor.id).delete_all
      Client.where(id: actor.id).delete_all
    end
    RpBaseAppSession.where(id: session.id).delete_all if session
    RpBaseAppOpSessionBinding.where(id: anchor.id).delete_all if anchor
    if identity
      RpBaseAppIdentityBinding.where(id: identity.id).delete_all
      RpBaseAppPrincipal.where(id: identity.principal_id).delete_all
    end
  end

  private

  def wait_for_client_lock(pids)
    connection = AppZenithRecord.lease_connection.raw_connection
    Timeout.timeout(10) do
      pids.each do |pid|
        until connection.exec_params(
          "SELECT cardinality(pg_blocking_pids($1::integer))", [pid],
        ).getvalue(0, 0).to_i.positive?
          Thread.pass
        end
      end
    end
  end

  def submit_apple_candidate(actor, reference, now)
    claims = { "operation" => "settings_social_link_admission", "attempt_ref" => reference, "exp" => now.to_i + 60 }
    admitted = RpSocialLinkExchangeOperation.call(claims:)

    assert_equal "admitted", admitted.status
    RpSocialLinkExchangeOperation.call(
      claims: claims.merge(
        "operation" => "settings_social_link_candidate", "sub" => actor.public_id, "provider" => "apple",
        "outcome" => "verified", "provider_issuer" => "https://appleid.apple.com",
        "provider_subject" => actor.public_id, "provider_audience" => "test.apple.client",
      ),
    )
  end
end

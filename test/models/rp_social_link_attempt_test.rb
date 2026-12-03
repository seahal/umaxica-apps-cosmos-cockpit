# frozen_string_literal: true

require "test_helper"

class RpSocialLinkAttemptTest < ActiveSupport::TestCase
  test "each link transition advances the tab version and records its applied edge" do
    cell = RpCellBinding.fetch("rp_base_app")
    now = RpBaseAppRecord.database_now
    rp_session = seed_rp_cell_session(
      cell:, issuer: rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id)),
      subject: PublicId.generate, sid: SecureRandom.uuid, absolute_expires_at: now + 1.hour,
    )
    attempt = RpSocialLinkAttempt.create!(
      public_id: PublicId.generate, rp_session:, provider: "google", state: "issued",
      browser_binding_digest: SecureRandom.random_bytes(32), attempt_ref_digest: SecureRandom.random_bytes(32),
      expires_at: now + RpSocialLinkAttempt::LIFETIME,
    )

    assert_raises(ArgumentError) { attempt.transition!(to: "completed", expected_version: 0, reason: "skipped") }
    attempt.transition!(to: "admitted", expected_version: 0, reason: "access_admitted")
    assert_raises(ArgumentError) do
      attempt.transition!(to: "candidate_received", expected_version: 0, reason: "stale")
    end
    identity = {
      provider: "google",
      issuer: "https://accounts.google.com",
      subject: "private-provider-subject",
      audience: "google-client",
    }
    candidate_digest = RpSocialLinkReferencesValue.candidate_digest(**identity)
    result_reference = RpSocialLinkReferencesValue.result_reference(
      attempt_digest: attempt.attempt_ref_digest, candidate_digest:,
    )
    candidate = RpSocialLinkCandidate.create!(
      attempt:, issuer: identity.fetch(:issuer), subject: identity.fetch(:subject), audience: identity.fetch(:audience),
      candidate_digest:, result_ref_digest: Digest::SHA256.digest(result_reference),
      created_at: now,
    )
    attempt.transition!(to: "candidate_received", expected_version: 1, reason: "candidate_verified")
    attempt.transition!(to: "completed", expected_version: 2, reason: "binding_committed")

    edges = [
      ["issued", "admitted", 1],
      ["admitted", "candidate_received", 2],
      ["candidate_received", "completed", 3],
    ]

    assert_equal edges, attempt.transitions.order(:version).pluck(:from_state, :to_state, :version)
    assert_equal result_reference, RpSocialLinkReferencesValue.result_reference(
      attempt_digest: attempt.attempt_ref_digest, candidate_digest: candidate.reload.candidate_digest,
    )
    assert_predicate candidate, :readonly?
    assert_equal "private-provider-subject", candidate.reload.subject
    raw_subject = RpBaseAppRecord.lease_connection.select_value(
      RpSocialLinkCandidate.where(id: candidate.id).select(:subject).to_sql,
    )

    assert_not_includes raw_subject, "private-provider-subject"
  end
end

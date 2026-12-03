# frozen_string_literal: true

require "test_helper"

class RpSocialLinkIssuerTest < ActiveSupport::TestCase
  test "only an unbound provider with live App evidence gets a fresh tab attempt" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    cell = RpCellBinding.fetch("rp_base_app")
    client = OidcClientRegistry.find!(cell.client_id)
    now = RpBaseAppRecord.database_now
    issuer = rp_test_issuer_for(client)
    sid = SecureRandom.uuid
    rp_session = seed_rp_cell_session(cell:, issuer:, subject: actor.public_id, sid:, absolute_expires_at: now + 1.hour)
    state = RpStepUpState.create!(
      public_id: PublicId.generate, rp_session:, state_digest: SecureRandom.hex(32),
      browser_binding_digest: SecureRandom.hex(32), nonce_digest: SecureRandom.hex(32),
      pkce_challenge: SecureRandom.urlsafe_base64(32), pkce_verifier_ciphertext: "ciphertext:v1:link-test",
      issuer:, realm: "APP", client_id: cell.client_id, return_target: "/identity/social/google",
      initiating_generation: 0, state_id: RpStepUpStateStatus::PENDING, expires_at: now + 10.minutes,
    )
    row = RpBaseAppSessionStepUpEvidence.create!(
      rp_session:, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["email"], auth_time: now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
    evidence = StepUpEvidenceValue.new(
      acr: row.acr, amr: row.amr, auth_time: row.auth_time, sid:, sub: actor.public_id,
      client_id: cell.client_id, aud: [client.aud], jti: row.id_token_jti_digest,
    )
    ClientExternalIdentity.create!(
      client: actor, provider: "apple", issuer: "https://appleid.apple.com", subject: actor.public_id,
      audience: "apple-client", verification_authority: "verified-ceremony", verified_at: now,
      state: "consent_revoked",
    )
    args = { actor:, session: rp_session, browser_binding: SecureRandom.urlsafe_base64(32) }

    assert_equal :verification_required, RpSocialLinkIssuer.call(**args, evidence: nil, provider: "google").status
    assert_equal :refused, RpSocialLinkIssuer.call(**args, evidence:, provider: "apple").status

    results =
      RpBaseAppRecord.stub(:database_now, now) do
        Array.new(2) { RpSocialLinkIssuer.call(**args, evidence:, provider: "google") }
      end

    assert_equal %i(issued issued), results.map(&:status)
    assert_equal 2, results.map(&:reference).uniq.size
    results.each do |result|
      attempt = RpSocialLinkAttempt.find_by!(attempt_ref_digest: Digest::SHA256.digest(result.reference))

      assert_equal rp_session.id, attempt.rp_session_id
      assert_equal "issued", attempt.state
      assert_equal now + 10.minutes, attempt.expires_at
      assert_equal RpSocialLinkReferencesValue.browser_digest(args.fetch(:browser_binding)),
                   attempt.browser_binding_digest
    end
  end
end

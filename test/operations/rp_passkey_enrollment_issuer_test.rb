# frozen_string_literal: true

require "test_helper"

class RpPasskeyEnrollmentIssuerTest < ActiveSupport::TestCase
  self.use_transactional_tests = false
  self.fixture_table_names = []

  setup do
    @actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    cell = RpCellBinding.fetch("rp_base_app")
    issuer = rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id))
    now = RpBaseAppRecord.database_now
    @session = seed_rp_cell_session(
      cell:, issuer:, subject: @actor.public_id, sid: SecureRandom.uuid, absolute_expires_at: now + 1.hour,
    )
    @anchor = RpBaseAppOpSessionBinding.find(@session.op_session_binding_id)
    @identity = RpBaseAppIdentityBinding.find(@anchor.identity_binding_id)
    @browser_binding = SecureRandom.urlsafe_base64(32)
  end

  teardown do
    if @session
      RpPasskeyEnrollment.where(rp_session_id: @session.id).delete_all
      RpBaseAppSession.where(id: @session.id).delete_all
      RpBaseAppOpSessionBinding.where(id: @anchor.id).delete_all if @anchor
      if @identity
        RpBaseAppIdentityBinding.where(id: @identity.id).delete_all
        RpBaseAppPrincipal.where(id: @identity.principal_id).delete_all
      end
    end
    if @actor
      ClientTotpCredential.where(user_id: @actor.id).delete_all
      Client.where(id: @actor.id).delete_all
    end
  end

  test "bootstrap issues an enrollment for a client that never held a verification method" do
    result = issue(evidence: nil, bootstrap: true)

    assert_equal :issued, result.status
    assert_equal 1, RpPasskeyEnrollment.where(rp_session_id: @session.id).count
  end

  test "bootstrap refuses once credential history exists, even when no method is usable" do
    ClientTotpCredential.create_for_user!(
      user: @actor, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::REVOKED,
      title: "Revoked authenticator", private_key: ROTP::Base32.random_base32,
    )

    result = issue(evidence: nil, bootstrap: true)

    assert_equal :verification_required, result.status
    assert_not RpPasskeyEnrollment.exists?(rp_session_id: @session.id)
  end

  test "an ordinary enrollment without Step-Up evidence is refused for a first-contact client" do
    result = issue(evidence: nil, bootstrap: false)

    assert_equal :verification_required, result.status
    assert_not RpPasskeyEnrollment.exists?(rp_session_id: @session.id)
  end

  test "bootstrap combined with Step-Up evidence is a caller error" do
    assert_raises(ArgumentError) { issue(evidence: Object.new, bootstrap: true) }
  end

  private

  def issue(evidence:, bootstrap:)
    RpPasskeyEnrollmentIssuer.call(
      actor: @actor, session: @session, evidence:, bootstrap:, browser_binding: @browser_binding,
    )
  end
end

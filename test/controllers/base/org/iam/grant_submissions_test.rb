# frozen_string_literal: true

require "test_helper"

class Base::Org::Iam::GrantSubmissionsTest < ActionDispatch::IntegrationTest
  setup do
    @host = ENV.fetch("PUBLIC_BASE_STAFF_URL")
    host! @host
    https!
    @operator = Operator.create!(
      security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE,
      visibility_id: OperatorVisibility::STAFF,
    )
    @other = Operator.create!(
      security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE,
      visibility_id: OperatorVisibility::STAFF,
    )
    register_passkeys(@operator)
  end

  test "Governance grant records retain the ticket format and 64 character boundary" do
    [[nil, true], ["", false], ["A" * 63, true], ["A" * 64, true], ["A" * 65, false],
     ["!ticket", false],].each do |ticket, valid|
      grant = OperatorCapabilityGrant.new(
        operator: @other, granted_by_operator: @operator, origin: "grant",
        capability: OperatorCapabilityGrant::TECH_ACCESS, reason_code: "duty_assignment",
        starts_at: 1.minute.ago, expires_at: 1.day.from_now, ticket_id: ticket,
      )

      assert_equal valid, grant.valid?, grant.errors.full_messages.inspect
      assert_predicate grant.errors[:ticket_id], :any? unless valid
    end
  end

  test "submission inputs never grant or audit success without step-up" do
    [OperatorCapabilityGrant::IAM_CAPABILITY_READ, OperatorCapabilityGrant::IAM_CAPABILITY_GRANT,
     OperatorCapabilityGrant::TECH_ACCESS,].each do |capability|
      OperatorCapabilityGrant.create!(
        operator: @operator, origin: "bootstrap", capability: capability,
        reason_code: "bootstrap", starts_at: 1.minute.ago, expires_at: 1.day.from_now,
      )
    end
    headers = as_staff_headers(@operator, host: @host)
    before_count = OperatorCapabilityGrant.count
    before_audits = Chronicle.where(action: "iam.capability.granted").count
    [nil, "", 0, "not-a-uuid", SecureRandom.uuid].each do |operation_id|
      post base_org_iam_grants_url(host: @host),
           params: { operator_public_id: @other.public_id,
                     capability: OperatorCapabilityGrant::TECH_ACCESS,
                     reason_code: "duty_assignment",
                     duration_days: "30",
                     operation_id: operation_id, },
           headers: headers

      assert_response :unauthorized
      assert_equal before_count, OperatorCapabilityGrant.count
      assert_equal before_audits, Chronicle.where(action: "iam.capability.granted").count
    end
  end

  test "confirmed revocation can be resubmitted with the same outcome and audit" do
    headers = revocation_headers
    grant = bootstrap_grant(@other, OperatorCapabilityGrant::TECH_ACCESS)
    operation_id = SecureRandom.uuid

    submit_revocation(grant, operation_id, headers)

    assert_response :see_other
    location = response.location
    revoked_at = grant.reload.revoked_at

    assert revoked_at

    submit_revocation(grant, operation_id, headers)

    assert_response :see_other
    assert_equal location, response.location
    assert_equal revoked_at, grant.reload.revoked_at
    assert_equal "succeeded", Chronicle.find_by!(event_uuid: operation_id).result
    assert_equal 1, Chronicle.where(event_uuid: operation_id).count
    assert_equal 1, OrgIamOperationOutcome.where(operation_id:).count

    submit_revocation(grant, operation_id, headers, reason: "access_review")

    assert_response :conflict

    other_grant = bootstrap_grant(@other, OperatorCapabilityGrant::SUPPORT_CONSOLE_READ)
    submit_revocation(other_grant, operation_id, headers)

    assert_response :conflict
    assert_nil other_grant.reload.revoked_at

    evidence = RpBaseOrgSessionStepUpEvidence.find_by!(
      rp_session: @revocation_session,
    )
    evidence.update!(auth_time: RpBaseOrgRecord.database_now.to_i - 300)
    submit_revocation(grant, operation_id, headers)

    assert_response :unauthorized

    read_grant = @operator.capability_grants.find_by!(capability: OperatorCapabilityGrant::IAM_CAPABILITY_READ)
    read_grant.revoke!(by: @operator, reason_code: "duty_ended")
    submit_revocation(grant, operation_id, headers)

    assert_redirected_to "https://#{@host}/"
  end

  test "last holder rejection is durable even if another holder is added before resubmission" do
    headers = revocation_headers
    grant = bootstrap_grant(@other, OperatorCapabilityGrant::IAM_CAPABILITY_GRANT)
    operation_id = SecureRandom.uuid

    submit_revocation(grant, operation_id, headers)

    assert_response :unprocessable_content
    assert_includes response.body, I18n.t("base.org.admin.errors.last_holder")
    bootstrap_grant(@operator, OperatorCapabilityGrant::IAM_CAPABILITY_GRANT)

    submit_revocation(grant, operation_id, headers)

    assert_response :unprocessable_content
    assert_includes response.body, I18n.t("base.org.admin.errors.last_holder")
    assert_nil grant.reload.revoked_at
    audit = Chronicle.find_by!(event_uuid: operation_id)

    assert_equal "failed", audit.result
    assert_equal "last_holder", audit.changeset.fetch("rejection")
    assert_equal 1, Chronicle.where(event_uuid: operation_id).count
    assert_not OrgIamOperationOutcome.exists?(operation_id:)
  end

  test "another authorized operator cannot replay a confirmed revocation" do
    grant = bootstrap_grant(@other, OperatorCapabilityGrant::TECH_ACCESS)
    operation_id = SecureRandom.uuid
    submit_revocation(grant, operation_id, revocation_headers)

    assert_response :see_other

    revoked_at = grant.reload.revoked_at
    register_passkeys(@other)
    reset!
    https!
    submit_revocation(grant, operation_id, revocation_headers(actor: @other))

    assert_response :conflict
    assert_equal revoked_at, grant.reload.revoked_at
    assert_equal @operator.id, Chronicle.find_by!(event_uuid: operation_id).actor_id
    assert_equal 1, OrgIamOperationOutcome.where(operation_id:).count
  end

  test "audit store read failure prevents the revocation" do
    headers = revocation_headers
    grant = bootstrap_grant(@other, OperatorCapabilityGrant::TECH_ACCESS)
    operation_id = SecureRandom.uuid

    Chronicle.stub(:find_by, ->(**) { raise ActiveRecord::ConnectionNotEstablished }) do
      submit_revocation(grant, operation_id, headers)

      assert_response :service_unavailable
    end

    assert_nil grant.reload.revoked_at
    assert_not Chronicle.exists?(event_uuid: operation_id)
    assert_not OrgIamOperationOutcome.exists?(operation_id:)
  end

  test "audit result failure leaves a committed revocation unconfirmed on resubmission" do
    headers = revocation_headers
    grant = bootstrap_grant(@other, OperatorCapabilityGrant::TECH_ACCESS)
    operation_id = SecureRandom.uuid

    ChronicleResultWriter.stub(:call, ->(**) { raise ActiveRecord::ConnectionNotEstablished }) do
      submit_revocation(grant, operation_id, headers)

      assert_response :service_unavailable
    end

    revoked_at = grant.reload.revoked_at

    assert revoked_at
    submit_revocation(grant, operation_id, headers)

    assert_response :service_unavailable
    assert_equal revoked_at, grant.reload.revoked_at
    assert_equal "intent", Chronicle.find_by!(event_uuid: operation_id).result
    assert_equal 1, OrgIamOperationOutcome.where(operation_id:).count
  end

  private

  def register_passkeys(actor)
    2.times do
      OperatorPasskey.create!(
        staff: actor, webauthn_id: SecureRandom.urlsafe_base64(32),
        external_id: SecureRandom.uuid, public_key: "test-public-key",
        status_id: OperatorPasskeyStatus::ACTIVE,
      )
    end
  end

  def bootstrap_grant(operator, capability)
    OperatorCapabilityGrant.create!(
      operator:, origin: "bootstrap", capability:, reason_code: "bootstrap",
      starts_at: 1.minute.ago, expires_at: 1.day.from_now,
    )
  end

  def revocation_headers(actor: @operator)
    bootstrap_grant(actor, OperatorCapabilityGrant::IAM_CAPABILITY_READ)
    bootstrap_grant(actor, OperatorCapabilityGrant::IAM_CAPABILITY_REVOKE)
    action = "iam.capability.revoked"
    code = ChronicleRecordPolicy.retention_policy_code_for(action:)
    ChronicleRetentionPolicy.find_or_create_by!(code:) do |policy|
      policy.name = code.capitalize
      policy.permanent = code == "permanent"
      policy.duration_days = 365 unless policy.permanent
    end

    cell = RpCellBinding.fetch("rp_base_org")
    issuer = rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id))
    session = seed_rp_cell_session(
      cell:, issuer:, subject: actor.public_id, sid: SecureRandom.uuid, absolute_expires_at: 1.hour.from_now,
    )
    session.update!(visa_status_valid_until: RpBaseOrgRecord.database_now + 300.seconds)
    @revocation_session = session
    state = RpBaseOrgStepUpState.create!(
      public_id: SecureRandom.hex(11).first(21), rp_session: session,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:test-value", issuer: session.op_session_binding.issuer,
      realm: "ORG", client_id: "base-org-ww", return_target: "/iam/grants",
      initiating_generation: session.installed_generation, state_id: RpBaseOrgStepUpStateStatus::INSTALLED,
      expires_at: 10.minutes.from_now,
    )
    RpBaseOrgSessionStepUpEvidence.create!(
      rp_session: session, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["passkey"], auth_time: RpBaseOrgRecord.database_now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
    cookie = "#{OidcRpBrowserCredentialContract::SESSION_COOKIE}=#{session.public_id}"
    host_headers(@host).merge("Cookie" => cookie, "HTTP_COOKIE" => cookie)
  end

  def submit_revocation(grant, operation_id, headers, reason: "duty_ended")
    as_rp_cell("base-org-ww") do
      post(
        base_org_iam_grant_revocation_url(grant.public_id, host: @host),
        params: { operation_id:, reason_code: reason }, headers:,
      )
    end
  end
end

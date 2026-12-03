# frozen_string_literal: true

require "test_helper"

class AccessOwnedFeatureUnavailabilityTest < ActiveSupport::TestCase
  self.fixture_table_names = []

  test "ClientSecretAuditOutboxPurger.call! refuses unavailable authority" do
    assert_no_difference -> { ClientSecretCredential.count + OperatorSecretCredential.count } do
      assert_raises(AccessOpDataUnavailableError) { ClientSecretAuditOutboxPurger.call!(record: nil) }
    end
  end

  test "ClientSecretClaimFinalizer.call! refuses unavailable authority" do
    assert_no_difference -> { ClientSecretCredential.count + OperatorSecretCredential.count } do
      assert_raises(AccessOpDataUnavailableError) { ClientSecretClaimFinalizer.call!(record: nil) }
    end
  end

  test "ClientSecretCredentialPurger.call! refuses unavailable authority" do
    assert_no_difference -> { ClientSecretCredential.count + OperatorSecretCredential.count } do
      assert_raises(AccessOpDataUnavailableError) { ClientSecretCredentialPurger.call!(record: nil) }
    end
  end

  test "ClientSecretIssuancePurger.call_omitted! refuses unavailable authority" do
    assert_no_difference -> { ClientSecretCredential.count + OperatorSecretCredential.count } do
      assert_raises(AccessOpDataUnavailableError) { ClientSecretIssuancePurger.call_omitted!(record: nil) }
    end
  end

  test "ClientSecretIssuancePurger.call_confirmed! refuses unavailable authority" do
    assert_no_difference -> { ClientSecretCredential.count + OperatorSecretCredential.count } do
      assert_raises(AccessOpDataUnavailableError) { ClientSecretIssuancePurger.call_confirmed!(record: nil) }
    end
  end

  test "ClientSecretIssuancePurger.call! refuses unavailable authority" do
    assert_no_difference -> { ClientSecretCredential.count + OperatorSecretCredential.count } do
      assert_raises(AccessOpDataUnavailableError) { ClientSecretIssuancePurger.call!(record: nil) }
    end
  end

  test "ClientSecretManualReattemptIssuer.call! refuses unavailable authority" do
    assert_no_difference -> { ClientSecretCredential.count + OperatorSecretCredential.count } do
      assert_raises(AccessOpDataUnavailableError) { ClientSecretManualReattemptIssuer.call!(record: nil) }
    end
  end

  test "ClientSecretManualReservationIssuer refuses missing RP authority" do
    assert_no_difference "ClientSecretIssuance.count" do
      assert_raises(ClientSecretManualReservationIssuer::Denied) do
        ClientSecretManualReservationIssuer.call!(
          actor_context: ActorValuesContext.empty, token: nil, operation_id: SecureRandom.uuid,
          expires_after: 1.minute, step_up_evidence: nil, browser_nonce: nil,
        )
      end
    end
  end

  test "ClientSecretNameCommitter refuses missing credential authority" do
    assert_no_difference "ClientSecretAuditOutbox.count" do
      assert_raises(ClientSecretNameCommitter::Denied) do
        ClientSecretNameCommitter.call!(
          actor_context: ActorValuesContext.empty, token: nil, credential: nil,
          name: "Name", step_up_evidence: nil, browser_nonce: nil,
        )
      end
    end
  end

  test "ClientSecretRevocationCommitter refuses missing credential authority" do
    assert_no_difference "ClientSecretAuditOutbox.count" do
      assert_raises(ClientSecretRevocationCommitter::Denied) do
        ClientSecretRevocationCommitter.call!(
          actor_context: ActorValuesContext.empty, token: nil, credential: nil,
          purge_after: 1.day, step_up_evidence: nil, browser_nonce: nil,
        )
      end
    end
  end

  test "CredentialSecurityTransition.call refuses unavailable authority" do
    assert_no_difference -> { ClientSecretCredential.count + OperatorSecretCredential.count } do
      assert_raises(AccessOpDataUnavailableError) { CredentialSecurityTransition.call(record: nil) }
    end
  end

  test "OperatorSecretCredentialsCreate.call refuses unavailable authority" do
    assert_no_difference -> { ClientSecretCredential.count + OperatorSecretCredential.count } do
      assert_raises(AccessOpDataUnavailableError) { OperatorSecretCredentialsCreate.call(record: nil) }
    end
  end

  test "OperatorSecretCredentialsUpdate.call refuses unavailable authority" do
    assert_no_difference -> { ClientSecretCredential.count + OperatorSecretCredential.count } do
      assert_raises(AccessOpDataUnavailableError) { OperatorSecretCredentialsUpdate.call(record: nil) }
    end
  end

  test "OperatorSecretCredentialsDestroy.call refuses unavailable authority" do
    assert_no_difference -> { ClientSecretCredential.count + OperatorSecretCredential.count } do
      assert_raises(AccessOpDataUnavailableError) { OperatorSecretCredentialsDestroy.call(record: nil) }
    end
  end

  test "RetentionCrossDatabaseChildPurge.call refuses unavailable authority" do
    assert_no_difference -> { ClientSecretCredential.count + OperatorSecretCredential.count } do
      assert_raises(AccessOpDataUnavailableError) { RetentionCrossDatabaseChildPurge.call(actor: Client.new) }
    end
  end

  test "OrgIamPrincipalCommitter.call refuses unavailable authority" do
    assert_no_difference -> { ClientSecretCredential.count + OperatorSecretCredential.count } do
      assert_raises(AccessOpDataUnavailableError) { OrgIamPrincipalCommitter.call(record: nil) }
    end
  end

  test "secret lifecycle refuses missing remote retention authority" do
    assert_raises(AccessOpDataUnavailableError) { ClientSecretLifecycleJob.perform_now }
  end
end

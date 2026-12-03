# frozen_string_literal: true

require "test_helper"

class ClientWithdrawalExportOperationTest < ActiveSupport::TestCase
  test "one request per confirmation is generated asynchronously as an encrypted allowlisted document" do
    now = Client.database_now
    client = Client.create!(
      status_id: ClientStatus::ACTIVE, security_mode_id: SecurityModeConfigurable::NORMAL, deactivated_at: now,
    )
    ClientEmail.create!(
      user: client, address: "withdrawal-export@example.test", user_email_status_id: ClientEmailStatus::VERIFIED,
      confirm_policy: "1",
    ).update!(binding_finalized_at: now)
    ClientEmail.create!(user: client, address: "withdrawal-export-candidate@example.test", confirm_policy: "1")
    ClientTelephone.create!(
      user: client, number: "+14155552679", user_identity_telephone_status_id: ClientTelephoneStatus::VERIFIED,
    ).update!(binding_finalized_at: now)
    flow = ClientWithdrawalFlow.create!(client: client, status_id: ClientWithdrawalFlowStatus::DISCARDED)
    confirmation = ClientWithdrawalConfirmation.create!(
      client: client, client_withdrawal_flow: flow, cause: "self", confirmed_at: now,
      recovery_available_at: now + 3600, early_termination_available_at: now + 604_800,
      access_deadline_at: now + ClientWithdrawalConfirmation::ACCESS_WINDOW_SECONDS,
    )
    session = ExitSessionIssuer.call(confirmation: confirmation) { true }.session

    export = ClientWithdrawalExportOperation.request!(session: session)

    assert_equal export, ClientWithdrawalExportOperation.request!(session: session)
    assert_raises(ActiveRecord::RecordNotFound) do
      ClientWithdrawalExportOperation.download!(session: session, public_id: export.public_id)
    end

    ClientWithdrawalExportJob.perform_now
    file = ClientWithdrawalExportOperation.download!(session: session, public_id: export.public_id)

    assert_equal "ready", export.reload.status
    document = JSON.parse(file.payload)

    assert_equal %w(account emails format generated_at telephones withdrawal), document.keys.sort
    assert_equal(
      { "public_id" => client.public_id, "created_at" => client.created_at.utc.iso8601(6) },
      document["account"],
    )
    assert_equal "umaxica-withdrawal-export/1", document["format"]
    assert_equal [{ "address" => "withdrawal-export@example.test" }], document["emails"]
    assert_equal [{ "number" => "+14155552679" }], document["telephones"]
    assert_equal file.payload.bytesize, file.byte_size
    assert_equal Digest::SHA256.hexdigest(file.payload), file.sha256
    assert_not_equal file.payload, file.ciphertext_for(:payload)

    client.with_lock do
      ClientWithdrawalExportOperation.revoke_for_confirmation!(confirmation: confirmation, now: Client.database_now)
    end
    ClientWithdrawalExportOperation.generate!(export_id: export.id)

    assert_equal "withdrawn", export.reload.status
    assert_not ClientWithdrawalExportFile.exists?(file.id)
  end

  test "expiry blocks retained files before cleanup and prevents generation" do
    now = Client.database_now
    started_at = now - ClientWithdrawalConfirmation::ACCESS_WINDOW_SECONDS
    client = Client.create!(
      status_id: ClientStatus::ACTIVE, security_mode_id: SecurityModeConfigurable::NORMAL, deactivated_at: started_at,
    )
    flow = ClientWithdrawalFlow.create!(client: client, status_id: ClientWithdrawalFlowStatus::DISCARDED)
    confirmation = ClientWithdrawalConfirmation.create!(
      client: client, client_withdrawal_flow: flow, cause: "forced", confirmed_at: started_at,
      recovery_available_at: started_at + 3600, early_termination_available_at: started_at + 604_800,
      access_deadline_at: now,
    )
    session = ClientExitSession.create!(
      client: client, client_withdrawal_confirmation: confirmation, public_id: PublicId.generate,
      token_digest: Digest::SHA256.digest(SecureRandom.urlsafe_base64(32)), status: "active",
      expires_at: now, status_changed_at: started_at,
    )
    export = ClientWithdrawalExport.create!(
      client: client, client_withdrawal_confirmation: confirmation, public_id: PublicId.generate,
      status: "ready", requested_at: started_at, status_changed_at: started_at,
    )
    file = ClientWithdrawalExportFile.create!(
      client_withdrawal_export: export, payload: "{}", byte_size: 2, sha256: Digest::SHA256.hexdigest("{}"),
    )

    assert_raises(ClientExitSession::Unavailable) do
      ClientWithdrawalExportOperation.download!(session: session, public_id: export.public_id)
    end
    assert ClientWithdrawalExportFile.exists?(file.id)
    ClientWithdrawalExportJob.perform_now
    ClientWithdrawalExportOperation.generate!(export_id: export.id)

    assert_equal "withdrawn", export.reload.status
    assert_not ClientWithdrawalExportFile.exists?(file.id)
  end
end

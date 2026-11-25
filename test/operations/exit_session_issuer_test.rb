# frozen_string_literal: true

require "test_helper"

class ExitSessionIssuerTest < ActiveSupport::TestCase
  test "an issued credential is scoped to its confirmation and sign out revokes it" do
    now = Client.database_now
    client = Client.create!(
      status_id: ClientStatus::ACTIVE, security_mode_id: SecurityModeConfigurable::NORMAL,
      deactivated_at: now,
    )
    flow = ClientWithdrawalFlow.create!(client: client, status_id: ClientWithdrawalFlowStatus::DISCARDED)
    confirmation = ClientWithdrawalConfirmation.create!(
      client: client, client_withdrawal_flow: flow, cause: "forced", confirmed_at: now,
      recovery_available_at: now + 3600, early_termination_available_at: now + 604_800,
      access_deadline_at: now + ClientWithdrawalConfirmation::ACCESS_WINDOW_SECONDS,
    )

    result = ExitSessionIssuer.call(confirmation: confirmation) { true }

    assert_equal result.session, ClientExitSession.authenticate(token: result.token)
    assert_not ClientExitPolicy.new(confirmation: confirmation, client: client, now: now + 3600).recover?
    assert_nil ClientExitSession.authenticate(token: "")
    assert_nil ClientExitSession.authenticate(token: "x" * 43)
    result.session.sign_out!

    assert_nil ClientExitSession.authenticate(token: result.token)
    assert_equal "signed_out", result.session.reload.status
  end

  test "issuing a session requires consumed proof" do
    now = Client.database_now
    client = Client.create!(
      status_id: ClientStatus::ACTIVE, security_mode_id: SecurityModeConfigurable::NORMAL,
      deactivated_at: now,
    )
    flow = ClientWithdrawalFlow.create!(client: client, status_id: ClientWithdrawalFlowStatus::DISCARDED)
    confirmation = ClientWithdrawalConfirmation.create!(
      client: client, client_withdrawal_flow: flow, cause: "self", confirmed_at: now,
      recovery_available_at: now + 3600, early_termination_available_at: now + 604_800,
      access_deadline_at: now + ClientWithdrawalConfirmation::ACCESS_WINDOW_SECONDS,
    )

    assert_no_difference "ClientExitSession.count" do
      assert_raises(ClientExitSession::Unavailable) { ExitSessionIssuer.call(confirmation: confirmation) { false } }
    end
  end
end

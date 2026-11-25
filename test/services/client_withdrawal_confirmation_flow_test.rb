# frozen_string_literal: true

require "test_helper"

class ClientWithdrawalConfirmationFlowTest < ActiveSupport::TestCase
  fixtures :clients

  test "preparation can be cancelled without freezing the client" do
    client = clients(:one)
    WithdrawalLifecycle.start!(actor: client)
    flow = client.client_withdrawal_flows.sole

    assert_no_difference "ClientWithdrawalConfirmation.count" do
      WithdrawalLifecycle.cancel!(actor: client)
    end

    assert_predicate flow.reload, :withdrawal_cancelled?
    assert_not client.reload.deactivated?
  end

  test "duplicate confirmation keeps the original snapshot and authentication stop" do
    client = clients(:one)
    WithdrawalLifecycle.start!(actor: client)

    assert_difference ["ClientWithdrawalConfirmation.count", "AppIdentityAuthenticationEvent.count"], 1 do
      WithdrawalLifecycle.suspend!(actor: client)
      WithdrawalLifecycle.suspend!(actor: client)
    end

    confirmation = ClientWithdrawalConfirmation.find_by!(client_id: client.id)

    assert_equal "self", confirmation.cause
    assert_equal client.reload.deactivated_at, confirmation.confirmed_at
    assert_equal 744 * 3600, confirmation.access_deadline_at - confirmation.confirmed_at
    assert_equal confirmation.access_deadline_at, client.purge_eligible_at
  end
end

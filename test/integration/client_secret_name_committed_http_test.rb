# frozen_string_literal: true

require "test_helper"

class ClientSecretNameCommittedHttpTest < ActionDispatch::IntegrationTest
  fixtures :clients, :client_secret_credentials

  test "an RP session without operation evidence cannot rename a Secret" do
    actor = clients(:one)
    credential = client_secret_credentials(:one)
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    headers = as_user_headers(actor, host:)
    headers = headers.merge("Sec-Fetch-Mode" => "cors", "Sec-Fetch-Dest" => "empty")
    original = credential.attributes

    assert_no_difference "ClientSecretAuditOutbox.count" do
      patch base_app_secret_url(credential.public_id, ri: "jp", host:), params: { name: "Unavailable rename" },
                                                                        headers: headers
    end

    assert_response :unauthorized
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_equal original, credential.reload.attributes
    assert_nil response.location
  end
end

# frozen_string_literal: true

require "test_helper"

class ExitSurfaceTest < ActionDispatch::IntegrationTest
  test "public app and org entry points return a cacheless unavailable page" do
    [ENV.fetch("PUBLIC_EXIT_SERVICE_URL"), ENV.fetch("PUBLIC_EXIT_STAFF_URL")].each do |host|
      host! host
      get "/"

      assert_response :service_unavailable
      assert_equal "no-store", response.headers.fetch("Cache-Control")
      assert_equal "no-referrer", response.headers.fetch("Referrer-Policy")
      assert_nil response.headers["X-Inertia"]
      assert_select "h1", I18n.t("exit.title")
      assert_select "form", count: 0
    end
  end

  test "app exit operations reject anonymous clients without rendering account information" do
    host! ENV.fetch("PUBLIC_EXIT_SERVICE_URL")
    get "/withdrawal"

    assert_response :not_found
    assert_equal "no-store", response.headers.fetch("Cache-Control")
    assert_empty response.body
  end

  test "org has no client exit operations and app exit has no normal account settings routes" do
    host! ENV.fetch("PUBLIC_EXIT_STAFF_URL")
    get "/withdrawal"

    assert_response :not_found

    host! ENV.fetch("PUBLIC_EXIT_SERVICE_URL")
    get "/identity/emails"

    assert_response :not_found
  end
  test "authenticated withdrawal page requires a same-origin token for sign-out" do
    ActionController::Base.allow_forgery_protection = true
    host = ENV.fetch("PUBLIC_EXIT_SERVICE_URL")
    host!(host)
    now = Client.database_now
    client = Client.create!(
      status_id: ClientStatus::ACTIVE, security_mode_id: SecurityModeConfigurable::NORMAL, deactivated_at: now,
    )
    flow = ClientWithdrawalFlow.create!(client: client, status_id: ClientWithdrawalFlowStatus::DISCARDED)
    confirmation = ClientWithdrawalConfirmation.create!(
      client: client, client_withdrawal_flow: flow, cause: "self", confirmed_at: now,
      recovery_available_at: now + 3600, early_termination_available_at: now + 604_800,
      access_deadline_at: now + ClientWithdrawalConfirmation::ACCESS_WINDOW_SECONDS,
    )
    result = ExitSessionIssuer.call(confirmation: confirmation) { true }
    cookies["exit-app"] = result.token

    get("/withdrawal")

    assert_response :ok
    assert_nil response.headers["X-Inertia"]
    assert_select "a[href='/recovery']", count: 0
    form_token = css_select('form[action="/session"] input[name="authenticity_token"]').sole["value"]

    delete("/session", headers: { "Sec-Fetch-Site" => "same-origin" })

    assert_response :unprocessable_content
    assert_equal "active", result.session.reload.status

    delete(
      "/session", params: { authenticity_token: form_token },
                  headers: { "Sec-Fetch-Site" => "same-site", "Origin" => "http://www.umaxica.app" },
    )

    assert_response :unprocessable_content
    assert_equal "active", result.session.reload.status

    delete(
      "/session", params: { authenticity_token: form_token },
                  headers: { "Sec-Fetch-Site" => "same-origin", "Origin" => "http://#{host}" },
    )

    assert_response :see_other
    assert_redirected_to "http://#{host}/"
    assert_equal "signed_out", result.session.reload.status
    assert_match(/exit-app=;/, Array(response.headers.fetch("Set-Cookie")).join("\n"))
    assert_no_match(/domain=/i, Array(response.headers.fetch("Set-Cookie")).join("\n"))

    cookies["exit-app"] = result.token
    get("/withdrawal")

    assert_response :not_found
  ensure
    ActionController::Base.allow_forgery_protection =
      Rails.configuration.action_controller.allow_forgery_protection
  end

  test "range requests for a retained file after the withdrawal deadline are refused" do
    host! ENV.fetch("PUBLIC_EXIT_SERVICE_URL")
    now = Client.database_now
    confirmed_at = now - ClientWithdrawalConfirmation::ACCESS_WINDOW_SECONDS
    client = Client.create!(
      status_id: ClientStatus::ACTIVE, security_mode_id: SecurityModeConfigurable::NORMAL, deactivated_at: confirmed_at,
    )
    flow = ClientWithdrawalFlow.create!(client: client, status_id: ClientWithdrawalFlowStatus::DISCARDED)
    confirmation = ClientWithdrawalConfirmation.create!(
      client: client, client_withdrawal_flow: flow, cause: "self", confirmed_at: confirmed_at,
      recovery_available_at: confirmed_at + 3600, early_termination_available_at: confirmed_at + 604_800,
      access_deadline_at: now,
    )
    token = SecureRandom.urlsafe_base64(32)
    ClientExitSession.create!(
      client: client, client_withdrawal_confirmation: confirmation, public_id: PublicId.generate,
      token_digest: Digest::SHA256.digest(token), status: "active", expires_at: now, status_changed_at: confirmed_at,
    )
    export = ClientWithdrawalExport.create!(
      client: client, client_withdrawal_confirmation: confirmation, public_id: PublicId.generate,
      status: "ready", requested_at: confirmed_at, status_changed_at: confirmed_at,
    )
    file = ClientWithdrawalExportFile.create!(
      client_withdrawal_export: export, payload: "{}", byte_size: 2, sha256: Digest::SHA256.hexdigest("{}"),
    )
    cookies["exit-app"] = token

    get "/exports/#{export.public_id}", headers: { "Range" => "bytes=0-0" }

    assert_response :not_found
    assert_equal "no-store", response.headers.fetch("Cache-Control")
    assert_not response.headers.key?("Content-Disposition")
    assert ClientWithdrawalExportFile.exists?(file.id)
  end
end

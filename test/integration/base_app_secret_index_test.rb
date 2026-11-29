# frozen_string_literal: true

require "test_helper"
require_relative "../support/rp_cell_session_helper"

class BaseAppSecretIndexTest < ActionDispatch::IntegrationTest
  include RpCellSessionHelper

  fixtures :clients, :client_secret_credentials

  # Credential view cases in step_up_required_response_shape_test.rb cover the document redirect,
  # the non-document 401, and the absence of Secret metadata without current evidence.
  test "a Base APP RP session with current Step-Up can read only its client's secret metadata" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host! host
    https!
    client = clients(:one)
    client.update!(status_id: ClientStatus::ACTIVE)
    owned = client_secret_credentials(:one)
    foreign = client_secret_credentials(:two)

    as_rp_cell("base-app-ww") do
      headers = as_user_headers(client, host:, select_available_app_persona: false).merge(
        "X-Inertia" => "true",
        "X-Inertia-Version" => ViteRuby.digest,
      )
      install_current_step_up!(headers)

      get base_app_secrets_path(ri: "jp"), headers: headers

      assert_response :success
      assert_includes response.headers["Cache-Control"], "no-store"
      props = response.parsed_body.fetch("props")
      expected_row = {
        "key" => owned.public_id,
        "cells" => [owned.name],
        "href" => base_app_secret_path(owned.public_id, ri: "jp"),
      }

      assert_equal [expected_row], props.fetch("rows")
      assert props.key?("add_unavailable_message")
      assert_not props.key?("add_link")
      assert_not_includes response.body, foreign.name
      assert_not_includes response.body, owned.password_digest

      get base_app_secret_path(owned.public_id, ri: "jp"), headers: headers

      assert_response :success
      props = response.parsed_body.fetch("props")

      assert_equal [owned.name], props.fetch("fields").pluck("description")
      assert props.key?("notice")
      assert_not props.key?("action")
      assert_not_includes response.body, owned.password_digest

      get base_app_secret_path(foreign.public_id, ri: "jp"), headers: headers

      assert_response :not_found
      assert_not_includes response.body, foreign.name
    end
  end

  private

  def install_current_step_up!(headers)
    session_id = Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).fetch(
      OidcRpBrowserCredentialContract::SESSION_COOKIE,
    )
    rp_session = RpBaseAppSession.includes(:op_session_binding).find_by!(public_id: session_id)
    now = RpBaseAppRecord.database_now
    cell = RpStepUpCellRegistry.fetch(RpCellBinding.for_client("base-app-ww"))
    step_up_state = cell.state_class.create!(
      public_id: SecureRandom.alphanumeric(21), rp_session:,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:test-value",
      issuer: rp_session.op_session_binding.issuer, realm: cell.cell.realm.upcase, client_id: "base-app-ww",
      return_target: base_app_secrets_path, initiating_generation: rp_session.installed_generation,
      state_id: cell.status_class::PENDING, expires_at: now + 15.minutes,
    )
    RpBaseAppSessionStepUpEvidence.create!(
      rp_session:, rp_step_up_state: step_up_state, acr: StepUpEvidenceResolver::STEP_UP_ACR, amr: ["passkey"],
      auth_time: now.to_i, id_token_jti_digest: SecureRandom.hex(32),
    )
  end
end

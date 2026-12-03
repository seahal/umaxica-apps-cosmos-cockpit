# frozen_string_literal: true

require "test_helper"

class BaseSignInArrivalTest < ActionDispatch::IntegrationTest
  fixtures :clients, :operators

  test "arrival requires the exact committed App or Org RP session and uses only the saved local destination" do
    { app: clients(:one), org: operators(:one) }.each do |realm, actor|
      hosts = Rails.configuration.x.boot_config.fetch(:hosts)
      host = (realm == :app) ? hosts.base_service.host : hosts.base_staff.host
      session_id = PublicId.generate
      as_rp_cell("base-#{realm}-ww") do
        open_session do |browser|
          browser.host!(host)
          browser.https!
          headers = browser_headers(realm, actor, host, session_id)
          browser.get("/sign/in/arrival", params: { ri: "jp" }, headers:)

          assert_equal 404, browser.response.status

          cookie = Rack::Utils.parse_cookies_header(headers.fetch("Cookie"))
          session_model = (realm == :app) ? RpBaseAppSession : RpBaseOrgSession
          rp_session = session_model.find_by!(public_id: cookie.fetch(OidcRpBrowserCredentialContract::SESSION_COOKIE))
          commit_arrival(realm, actor, rp_session)
          browser.get(
            "/sign/in/arrival", params: { ri: "jp", return_target: "https://external.example.test/" }, headers:,
          )

          assert_equal 303, browser.response.status
          assert_equal "https://#{host}/identity/experience", browser.response.location
          assert_includes browser.response.headers.fetch("Cache-Control"), "no-store"
          assert_equal "no-referrer", browser.response.headers.fetch("Referrer-Policy")
        end
      end
      open_session do |browser|
        browser.host!(host)
        browser.https!
        browser.get("/sign/in/arrival", params: { ri: "jp" }, headers: { "Accept" => "application/json" })

        assert_equal 401, browser.response.status
      end
    end
  end

  private

  def browser_headers(realm, actor, host, session_public_id)
    if realm == :app
      as_user_headers(actor, host:, session_public_id:, select_available_app_persona: false)
    else
      as_staff_headers(actor, host:, session_public_id:)
    end
  end

  def commit_arrival(realm, actor, rp_session)
    attempt_model = RpLoginAttemptPersistence.model_for(realm)
    attempt = attempt_model.create!(
      client_id: attempt_model::CLIENT_ID, issuer: "https://visa.umaxica.#{realm}",
      handle_digest: SecureRandom.random_bytes(32), state_digest: SecureRandom.random_bytes(32),
      nonce: "nonce", verifier: "verifier", sender_key_version: "active", dpop_jkt: "dpop",
      return_path: "/identity/experience", status: "exchanging", expires_at: attempt_model.database_now + 10.minutes,
    )
    writer = BaseSignInCompletionWriter.new(realm:)
    completion = writer.create!(
      attempt:, reservation_public_id: PublicId.generate, subject_ref: actor.public_id,
      browser_reference_digest: SecureRandom.random_bytes(32), deadline_at: attempt.expires_at, review_required: false,
    )
    tuple = (realm == :app) ? %w(avatar persona organization unit) : %w(agent bureau unit)
    staged = writer.stage_selection!(completion:, revision: completion.revision, selection: tuple)
    activating = writer.begin_activation!(completion: staged, revision: staged.revision)
    writer.commit!(completion: activating, revision: activating.revision) { rp_session }
  end
end

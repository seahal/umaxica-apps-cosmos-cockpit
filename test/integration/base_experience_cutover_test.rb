# frozen_string_literal: true

require "test_helper"
require_relative "../support/rp_cell_session_helper"

class BaseExperienceCutoverTest < ActionDispatch::IntegrationTest
  include RpCellSessionHelper

  fixtures :clients, :operators, :client_totp_credentials, :operator_passkeys

  PUBLIC_HOSTS = %w(base.app.localhost base.com.localhost base.org.localhost).freeze

  test "all Base hosts serve the guest entry and independent consent API" do
    PUBLIC_HOSTS.each do |hostname|
      open_session do |browser|
        browser.host!(hostname)
        browser.https!
        browser.get("/guest/experience", params: { ri: "jp" })

        assert_equal 200, browser.response.status, hostname
        browser.get("/api/v0/browser/consent", as: :json)

        assert_equal({ "show_banner" => true }, browser.response.parsed_body)
        browser.get("/preference", params: { ri: "jp" })

        assert_equal 404, browser.response.status
      end
    end
  end

  test "the App guest dashboard links to guest experience with region context" do
    host!("base.app.localhost")
    https!
    headers = { "X-Inertia" => "true", "X-Inertia-Version" => ViteRuby.digest }
    get("/guest", params: { ri: "jp" }, headers: headers)

    assert_response :ok
    assert_includes(response.headers.fetch("Cache-Control"), "no-store")
    page = response.parsed_body

    assert_equal("base/app/guests/show", page.fetch("component"))
    destination = page.fetch("props").fetch("links").sole.fetch("href")

    assert_equal("/guest/experience?ri=jp", destination)
    get(destination, headers: headers)

    assert_response :ok
  end

  test "the App browser settings link directly to the dashboard with region context" do
    host!("base.app.localhost")
    https!
    inertia_headers = { "X-Inertia" => "true", "X-Inertia-Version" => ViteRuby.digest }
    get("/browser", params: { ri: "jp" }, headers: inertia_headers)

    assert_response :ok
    assert_equal("/dashboard?ri=jp", response.parsed_body.fetch("props").fetch("back_link").fetch("href"))
  end

  test "browser reset forms are only on confirmation pages on every Base host" do
    inertia_headers = { "X-Inertia" => "true", "X-Inertia-Version" => ViteRuby.digest }
    reset_paths = { "/browser/consent" => "/browser/consent/reset", "/browser/affinity" => "/browser/affinity/edit" }

    PUBLIC_HOSTS.each do |hostname|
      open_session do |browser|
        browser.host!(hostname)
        browser.https!
        reset_paths.each do |index_path, confirmation_path|
          browser.get(index_path, params: { ri: "jp" }, headers: inertia_headers)

          assert_equal(200, browser.response.status)
          index = browser.response.parsed_body.fetch("props")

          assert_not(index.key?("reset"))
          reset_link = index.fetch("screens").find { |link| link.fetch("key") == "reset" }

          assert_equal(confirmation_path, URI.parse(reset_link.fetch("href")).path)
          browser.get(reset_link.fetch("href"), headers: inertia_headers)

          assert_equal(200, browser.response.status)
          confirmation = browser.response.parsed_body.fetch("props")

          assert_equal("reset", confirmation.fetch("kind"))
          assert_equal(index_path, URI.parse(confirmation.fetch("reset").fetch("action")).path)
          assert_equal(index_path, URI.parse(confirmation.fetch("back_link").fetch("href")).path)
        end
      end
    end
  end

  test "consent saves return to edit and resets return to the index on every Base host" do
    PUBLIC_HOSTS.each do |hostname|
      open_session do |browser|
        browser.host!(hostname)
        browser.https!
        browser.patch("/browser/consent?ri=jp", params: { consented: "false" })

        assert_equal(303, browser.response.status)
        assert_equal("https://#{hostname}/browser/consent/edit?ri=jp", browser.response.location)
        browser.follow_redirect!

        assert_equal(200, browser.response.status)
        browser.delete("/browser/consent?ri=jp")

        assert_equal(303, browser.response.status)
        assert_equal("https://#{hostname}/browser/consent?ri=jp", browser.response.location)
      end
    end
  end

  test "no region guest state refuses App and Org identity settings before redirect" do
    %w(base.app.localhost base.org.localhost).each do |hostname|
      host! hostname
      get "/identity/experience"

      assert_response :unauthorized
      assert_nil response.location
      get "/identity/experience/edit"

      assert_response :unauthorized
      assert_nil response.location
      get "/api/v0/identity/notification/web_push", as: :json

      assert_response :unauthorized
      assert_equal "urn:umaxica:problem:authentication-required", response.parsed_body.fetch("type")
    end
  end

  test "Com has no identity routes and Base JSON updates do not accept PUT" do
    host! "base.com.localhost"
    get "/identity/experience"

    assert_response :not_found
    get "/identity/experience/edit"

    assert_response :not_found
    get "/api/v0/identity/notification/web_push", as: :json

    assert_response :not_found

    PUBLIC_HOSTS.each do |hostname|
      host! hostname
      put "/api/v0/guest/experience/theme", params: { theme: "dark" }, as: :json

      assert_response :not_found
    end
  end

  test "CSRF refusal takes precedence over identity admission on an unsafe request" do
    ActionController::Base.allow_forgery_protection = true
    host!("base.app.localhost")

    patch("/api/v0/identity/experience/theme", params: { theme: "dark" }, as: :json)

    assert_response :forbidden
    assert_equal "urn:umaxica:problem:csrf-verification-failed", response.parsed_body.fetch("type")
  ensure
    ActionController::Base.allow_forgery_protection = Rails.configuration.action_controller.allow_forgery_protection
  end

  test "an explicit consent refusal suppresses the banner until reset and cannot be replayed after reset" do
    host! "base.com.localhost"
    https!
    patch "/api/v0/browser/consent", params: { consented: false }, as: :json

    assert_response :success
    assert_match(/__Host-consent=.*; path=\/;.*secure;.*httponly/i, Array(response.headers["Set-Cookie"]).join)
    reference = cookies["__Host-consent"]

    get "/api/v0/browser/consent", as: :json

    assert_equal({ "show_banner" => false }, response.parsed_body)
    delete "/browser/consent", params: { ri: "jp" }

    assert_response :see_other
    cookies["__Host-consent"] = reference
    get "/api/v0/browser/consent", as: :json

    assert_equal({ "show_banner" => true }, response.parsed_body)
  end

  test "region reset preserves unrelated Experience choices while removing explicit regional overrides" do
    host! "base.com.localhost"
    https!

    %w(language currency theme region).zip(%w(ja jpy dark us)).each do |item, value|
      patch "/guest/experience/#{item}", params: { ri: "jp", value: value }

      assert_response :see_other
    end

    reference = cookies["__Host-experience"]
    record = ComBrowserExperience.active_reference(host: "base.com.localhost", reference_digest: Digest::SHA256.digest(reference)).sole

    assert_equal({ "region" => "us", "theme" => "dark" }, record.explicit_values)

    get "/guest/experience/language/edit"

    assert_response :redirect
    assert_equal "us", Rack::Utils.parse_query(URI.parse(response.location).query).fetch("ri")

    get "/guest/experience/language/edit", params: { ri: "jp", lx: "en" }

    assert_response :success
    assert_equal "en", JSON.parse(css_select("script[data-page='app']").sole.text).dig("props", "chrome", "locale")

    delete "/guest/experience", params: { ri: "us" }

    assert_response :see_other
    cookies["__Host-experience"] = reference
    get "/api/v0/guest/experience/theme", as: :json

    assert_equal({ "theme" => "sy" }, response.parsed_body)
  end
  test "signed in App and Org refuse guest routes before region and own notification state" do
    actors = { "app" => clients(:one), "org" => operators(:one) }
    actors.each do |realm, actor|
      hostname =
        (realm == "app") ? Rails.configuration.x.boot_config.fetch(:hosts).base_service.host :
               Rails.configuration.x.boot_config.fetch(:hosts).base_staff.host
      open_session do |browser|
        browser.host!(hostname)
        browser.https!
        as_rp_cell("base-#{realm}-ww") do
          headers =
            if realm == "app"
              as_user_headers(actor, host: hostname, select_available_app_persona: false)
            else
              as_staff_headers(actor, host: hostname)
            end
          Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).each { |key, value| browser.cookies[key] = value }
          if realm == "app"
            browser.get("/guest")

            assert_equal(403, browser.response.status)
            assert_nil(browser.response.location)
            assert_includes(browser.response.headers.fetch("Cache-Control"), "no-store")
          end

          browser.get("/guest/experience")

          assert_equal(403, browser.response.status)
          assert_nil(browser.response.location)
          browser.patch("/api/v0/guest/experience/theme", params: { theme: "dark" }, as: :json)

          assert_equal(403, browser.response.status)
          inertia_headers = { "X-Inertia" => "true", "X-Inertia-Version" => ViteRuby.digest }
          experience_path = "/identity/experience"
          browser.get("/identity", params: { ri: "jp", lx: "ja" }, headers: inertia_headers)

          assert_equal(200, browser.response.status)
          hub = browser.response.parsed_body.fetch("props")
          sections = hub.fetch("sections")
          experience_section = sections.find { |section| section.fetch("heading") == "表示設定" }
          experience_link = experience_section.fetch("items").sole

          assert_equal("表示と言語", experience_link.fetch("label"))
          assert_equal(1, sections.sum { |section| section.fetch("items", []).count(experience_link) })

          assert_equal(experience_path, URI.parse(experience_link.fetch("href")).path)
          assert_equal("jp", Rack::Utils.parse_query(URI.parse(experience_link.fetch("href")).query).fetch("ri"))

          browser.get(experience_path, params: { ri: "jp" }, headers: inertia_headers)

          assert_equal(200, browser.response.status)
          index = browser.response.parsed_body.fetch("props")

          assert_equal("index", index.fetch("kind"))
          assert_not(index.key?("reset"))
          assert_equal("/identity?ri=jp", index.fetch("back_link").fetch("href"))
          assert_equal(
            [
              %w(regions), %w(languages timezones calendars clocks currencies),
              %w(themes densities motions screens paginations),
              %w(browser), %w(notification), %w(reset),
            ],
            index.fetch("groups").map { |group| group.fetch("items").pluck("key") },
          )
          reset_link = index.fetch("groups").last.fetch("items").sole.fetch("href")

          assert_equal("#{experience_path}/edit", URI.parse(reset_link).path)

          browser.get(reset_link, params: { ri: "jp" }, headers: inertia_headers)

          assert_equal(200, browser.response.status)
          confirmation = browser.response.parsed_body.fetch("props")

          assert_equal("reset", confirmation.fetch("kind"))
          assert_equal(experience_path, URI.parse(confirmation.fetch("reset").fetch("action")).path)
          assert_equal(experience_path, URI.parse(confirmation.fetch("back_link").fetch("href")).path)

          notification_path = "/api/v0/identity/notification/web_push"
          browser.get(notification_path, as: :json)

          assert_equal({ "web_push" => "unset" }, browser.response.parsed_body)
          %w(enabled disabled).each do |value|
            browser.patch(notification_path, params: { web_push: value }, as: :json)

            assert_equal({ "web_push" => value }, browser.response.parsed_body)
          end
          browser.get(notification_path, as: :json)

          assert_equal({ "web_push" => "disabled" }, browser.response.parsed_body)
        end
      end
    end
  end

  test "consent decisions are isolated between realms and previous evidence is retained" do
    host! "base.com.localhost"
    https!
    patch "/api/v0/browser/consent", params: { consented: true }, as: :json

    assert_response :success
    previous_reference = cookies["__Host-consent"]
    previous = ComBrowserConsent.find_by!(reference_digest: Digest::SHA256.digest(previous_reference))
    patch "/api/v0/browser/consent",
          params: { cookie: { consented: false, performant: true } }, as: :json

    assert_response :success
    assert_not response.parsed_body.dig("cookie", "performant")
    assert previous.reload.consented
    assert_equal "invalidated", previous.state
    assert_not_equal previous_reference, cookies["__Host-consent"]

    open_session do |browser|
      browser.host!("base.app.localhost")
      browser.https!
      browser.cookies["__Host-consent"] = previous_reference
      browser.get("/api/v0/browser/consent", as: :json)

      assert_equal({ "show_banner" => true }, browser.response.parsed_body)
    end
  end

  test "consent receipt is valid one second before expiry and invalid at and after expiry" do
    hostname = "base.com.localhost"
    host! hostname
    https!
    reference = SecureRandom.urlsafe_base64(32, false)
    expiry = Time.utc(2026, 12, 1, 0, 0, 0)
    ComBrowserConsent.create!(
      host: hostname, reference_digest: Digest::SHA256.digest(reference), state: "active",
      expires_at: expiry, decided_at: expiry - 180.days, policy_version: "1",
      consented: true, functional: true, performant: true, targetable: true,
    )
    cookies["__Host-consent"] = reference
    [-1, 0, 1].each do |offset|
      travel_to(expiry + offset) do
        get "/api/v0/browser/consent"

        assert_response :success
        assert_equal({ "show_banner" => offset >= 0 }, response.parsed_body)
      end
    end
  end

  test "stored language wins under both explicit regions and lx wins for its own request" do
    host! "base.com.localhost"
    https!
    patch "/guest/experience/language", params: { ri: "jp", value: "en" }

    assert_response :see_other
    %w(jp us).each do |region|
      get "/guest/experience/language/edit", params: { ri: region }

      assert_response :success
      assert_select "html[lang='en']"
    end
    get "/guest/experience/language/edit", params: { ri: "us", lx: "ja" }

    assert_response :success
    assert_select "html[lang='ja']"
  end

  test "invalidated Affinity cannot be read as active and reset leaves consent unchanged" do
    hostname = "base.com.localhost"
    host! hostname
    https!
    reference = SecureRandom.urlsafe_base64(32, false)
    affinity = ComBrowserAffinity.create!(
      host: hostname, reference_digest: Digest::SHA256.digest(reference),
      state: "active", expires_at: 1.day.from_now, last_sign_in_method: "passkey",
    )
    cookies["__Host-affinity"] = reference
    patch "/api/v0/browser/consent", params: { consented: true }, as: :json

    assert_response :success
    delete "/browser/affinity", params: { ri: "jp" }

    assert_response :see_other
    assert_equal "invalidated", affinity.reload.state
    assert_match(/__Host-affinity=;.*expires=/i, Array(response.headers["Set-Cookie"]).join)
    cookies["__Host-affinity"] = reference
    delete "/browser/affinity", params: { ri: "jp" }

    assert_response :see_other
    assert_equal "invalidated", affinity.reload.state
    get "/api/v0/browser/consent", as: :json

    assert_equal({ "show_banner" => false }, response.parsed_body)
  end

  test "advanced Org operator with one passkey is refused for notification but can choose consent" do
    actor = Operator.create!(security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE)
    OperatorPasskey.create!(
      staff: actor, webauthn_id: SecureRandom.urlsafe_base64(32), external_id: SecureRandom.uuid,
      public_key: "org-notification-key", sign_count: 0, description: "Active passkey",
      status_id: OperatorPasskeyStatus::ACTIVE,
    )
    hostname = Rails.configuration.x.boot_config.fetch(:hosts).base_staff.host
    host! hostname
    https!
    as_rp_cell("base-org-ww") do
      headers = as_staff_headers(actor, host: hostname)
      Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).each { |key, value| cookies[key] = value }

      assert_no_difference "OrgAccountNotification.count" do
        patch "/api/v0/identity/notification/web_push", params: { web_push: "enabled" }, as: :json

        assert_response :service_unavailable
        assert_equal "urn:umaxica:problem:service-unavailable", response.parsed_body.fetch("type")
      end

      patch "/api/v0/browser/consent", params: { consented: false }, as: :json

      assert_response :success
      get "/api/v0/browser/consent", as: :json

      assert_equal({ "show_banner" => false }, response.parsed_body)
    end
  end
end

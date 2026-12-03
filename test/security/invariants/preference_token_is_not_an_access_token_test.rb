# typed: false
# frozen_string_literal: true

require "test_helper"

module Security
  module Invariants
    # A signed display projection must never satisfy an identity endpoint.
    class PreferenceTokenIsNotAnAccessTokenTest < ActionDispatch::IntegrationTest
      test "a display snapshot in the access cookie does not authenticate a protected route" do
        host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
        host! host
        https!
        controls = PreferenceBrowserControlsRegistry.fetch(family: "base", surface: "app")
        patch controls.theme_endpoint_path,
              params: { theme: "system" }.to_json,
              headers: { "Accept" => "application/json", "Content-Type" => "application/json" }

        assert_response :ok
        display_snapshot = response.cookies.fetch(DisplaySnapshotCookie::NAME)

        assert_predicate display_snapshot, :present?

        cookies[AuthenticationCookieName.access] = display_snapshot
        get "/api/v0/identity/notification/web_push", headers: { "Accept" => "application/json" }

        assert_response :unauthorized
      end

      test "a display snapshot sent as a bearer token does not authenticate a protected route" do
        host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
        host! host
        https!
        controls = PreferenceBrowserControlsRegistry.fetch(family: "base", surface: "app")
        patch controls.theme_endpoint_path,
              params: { theme: "system" }.to_json,
              headers: { "Accept" => "application/json", "Content-Type" => "application/json" }

        assert_response :ok
        display_snapshot = response.cookies.fetch(DisplaySnapshotCookie::NAME)

        assert_predicate display_snapshot, :present?

        get "/api/v0/identity/notification/web_push",
            headers: { "Accept" => "application/json", "Authorization" => "Bearer #{display_snapshot}" }

        assert_response :unauthorized
      end
    end
  end
end

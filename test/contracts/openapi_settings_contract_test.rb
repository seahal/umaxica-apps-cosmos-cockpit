# frozen_string_literal: true

require "test_helper"
require_relative "../support/openapi_contract"

class OpenapiSettingsContractTest < ActionDispatch::IntegrationTest
  include OpenapiContract

  SURFACES = %w(app com org).freeze

  JSON_HEADERS = { "Accept" => "application/json", "Content-Type" => "application/json" }.freeze
  THEME = "/api/v0/guest/experience/theme"
  CONSENT = "/api/v0/browser/consent"

  SURFACES.each do |surface|
    test "#{surface} guest theme and browser consent conform to the bundled contract" do
      self.openapi_surface = surface
      host! "base.#{surface}.localhost"
      https!

      get THEME, headers: JSON_HEADERS

      assert_response :ok
      assert_equal({ "theme" => "sy" }, response.parsed_body)
      assert_openapi_conform 200

      patch THEME, params: { theme: "DARK" }.to_json, headers: JSON_HEADERS

      assert_response :ok
      assert_equal({ "theme" => "dr" }, response.parsed_body)
      assert_openapi_conform 200

      patch THEME, params: { theme: "li" }.to_json, headers: JSON_HEADERS

      assert_response :ok
      assert_equal({ "theme" => "li" }, response.parsed_body)
      assert_openapi_conform 200

      get CONSENT, headers: JSON_HEADERS

      assert_response :ok
      assert_equal({ "show_banner" => true }, response.parsed_body)
      assert_openapi_conform 200

      patch CONSENT, params: { consented: true }.to_json, headers: JSON_HEADERS

      assert_response :ok
      assert_openapi_conform 200

      patch CONSENT, params: { cookie: { consented: false, functional: true } }.to_json, headers: JSON_HEADERS

      assert_response :ok
      assert_equal(
        { "cookie" => { "consented" => false, "functional" => false, "performant" => false, "targetable" => false } },
        response.parsed_body,
      )
      assert_openapi_conform 200

      get CONSENT, headers: JSON_HEADERS

      assert_response :ok
      assert_equal({ "show_banner" => false }, response.parsed_body)
      assert_openapi_conform 200
    end

    test "#{surface} guest theme and browser consent errors conform to the bundled contract" do
      self.openapi_surface = surface
      host! "base.#{surface}.localhost"
      https!

      [{}, { theme: "" }, { theme: "sepia" }].each do |body|
        patch THEME, params: body.to_json, headers: JSON_HEADERS

        assert_response :unprocessable_content
        assert_openapi_response_conform 422
      end

      patch THEME, params: "theme=dark", headers: JSON_HEADERS.merge("Content-Type" => "text/plain")

      assert_response :unsupported_media_type
      assert_openapi_response_conform 415

      patch CONSENT, params: { cookie: { consented: "maybe" } }.to_json, headers: JSON_HEADERS

      assert_response :unprocessable_content
      assert_openapi_response_conform 422
    end
  end

  %w(app org).each do |surface|
    test "#{surface} identity APIs describe the signed-out refusal" do
      self.openapi_surface = surface
      host! "base.#{surface}.localhost"
      https!

      {
        "/api/v0/identity/experience/theme" => { theme: "dark" },
        "/api/v0/identity/notification/web_push" => { web_push: "enabled" },
      }.each do |path, body|
        get path, headers: JSON_HEADERS

        assert_response :unauthorized
        assert_openapi_response_conform 401

        patch path, params: body.to_json, headers: JSON_HEADERS

        assert_response :unauthorized
        assert_openapi_response_conform 401
      end
    end
  end
end

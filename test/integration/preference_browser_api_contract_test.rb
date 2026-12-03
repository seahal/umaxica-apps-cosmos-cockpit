# frozen_string_literal: true

require "test_helper"

class PreferenceBrowserApiContractTest < ActionDispatch::IntegrationTest
  HOSTS = %w(base.app.localhost base.com.localhost base.org.localhost).freeze
  CONSENT = "/api/v0/browser/consent"
  THEME = "/api/v0/guest/experience/theme"

  test "JSON reads return private default state on all three Base hosts" do
    HOSTS.each do |hostname|
      host! hostname
      get THEME

      assert_response :ok
      assert_equal "application/json", response.media_type
      assert_includes response.headers.fetch("Cache-Control"), "no-store"
      assert_equal({ "theme" => "sy" }, response.parsed_body)
      get CONSENT

      assert_response :ok
      assert_equal({ "show_banner" => true }, response.parsed_body)
      assert_nil cookies["__Host-consent"]
      assert_nil cookies["__Host-experience"]
    end
  end

  test "theme aliases are stored canonically and invalid fields preserve the last setting" do
    host! "base.com.localhost"
    https!

    %w(system li DARK).zip(%w(sy li dr)).each do |value, code|
      patch THEME, params: { theme: value }, as: :json

      assert_response :ok
      assert_equal({ "theme" => code }, response.parsed_body)
    end
    [nil, "", "unknown", { option: "dark" }].each do |value|
      patch THEME, params: { theme: value }, as: :json

      assert_response :unprocessable_content
      assert_equal "/theme", response.parsed_body.fetch("errors").sole.fetch("pointer")
    end

    get THEME

    assert_response :ok
    assert_equal({ "theme" => "dr" }, response.parsed_body)
  end

  test "invalid consent decisions produce a field-level problem and leave the banner visible" do
    host! "base.com.localhost"
    patch CONSENT, params: { cookie: { consented: true, functional: "unknown" } }, as: :json

    assert_response :unprocessable_content
    assert_equal "/cookie/functional", response.parsed_body.fetch("errors").sole.fetch("pointer")

    get CONSENT

    assert_equal({ "show_banner" => true }, response.parsed_body)
  end

  test "wrong media types and unacceptable responses are refused as JSON problems" do
    host! "base.com.localhost"
    patch THEME, params: '{"theme":"system"}', headers: { "Content-Type" => "text/plain" }

    assert_response :unsupported_media_type
    assert_equal "application/problem+json", response.media_type
    get THEME, headers: { "Accept" => "text/html" }

    assert_response :not_acceptable
    assert_equal "application/problem+json", response.media_type
  end

  test "a malformed JSON mutation cannot create a browser reference" do
    host! "base.com.localhost"
    assert_no_difference "ComBrowserExperience.count" do
      patch THEME, params: "{", headers: { "Content-Type" => "application/json" }

      assert_response :bad_request
      assert_equal "application/problem+json", response.media_type
    end
  end
end

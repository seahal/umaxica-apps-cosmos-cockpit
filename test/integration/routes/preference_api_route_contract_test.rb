# frozen_string_literal: true

require "test_helper"

class PreferenceApiRouteContractTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  HOSTS = begin
    hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    { app: hosts.base_service.host, com: hosts.base_corporate.host, org: hosts.base_staff.host }
  end.freeze

  BROWSER_ENDPOINTS = {
    "browser/consent" => "browser/consents",
    "guest/experience/theme" => "guest/experience/themes",
  }.freeze
  IDENTITY_ENDPOINTS = {
    "identity/experience/theme" => "identity/experience/themes",
    "identity/notification/web_push" => "identity/notification/web_pushes",
  }.freeze

  test "Base serves browser controls with GET and PATCH only" do
    HOSTS.each do |realm, host|
      BROWSER_ENDPOINTS.each do |path, controller|
        assert_browser_endpoint(realm, host, path, controller)
      end
    end
  end

  test "Base App and Org serve identity controls with GET and PATCH only" do
    %i(app org).each do |realm|
      IDENTITY_ENDPOINTS.each do |path, controller|
        assert_browser_endpoint(realm, HOSTS.fetch(realm), path, controller)
      end
    end
  end

  test "Base Com does not expose an identity controls API" do
    IDENTITY_ENDPOINTS.each_key do |path|
      %i(get patch put).each { |verb| assert_unroutable("https://#{HOSTS.fetch(:com)}/api/v0/#{path}", verb) }
    end
  end

  test "superseded Preference API paths are absent from Base" do
    HOSTS.each_value do |host|
      %w(theme cookie web_push).each do |resource|
        %i(get patch put).each do |verb|
          assert_unroutable("https://#{host}/api/v0/preferences/#{resource}", verb)
        end
      end
    end
  end

  test "retired web Preference paths are absent from Base" do
    HOSTS.each_value do |host|
      %w(theme cookie).each do |resource|
        %i(get patch put).each { |verb| assert_unroutable("https://#{host}/web/v0/#{resource}", verb) }
      end
    end
  end

  private

  def assert_browser_endpoint(realm, host, path, controller)
    url = "https://#{host}/api/v0/#{path}"
    { get: "show", patch: "update" }.each do |verb, action|
      result = Rails.application.routes.recognize_path(url, method: verb)

      assert_equal(
        { controller: "base/#{realm}/api/v0/#{controller}", action: }, result.slice(:controller, :action),
        "#{verb.upcase} #{url}",
      )
    end
    assert_unroutable(url, :put)
  end

  def assert_unroutable(url, verb)
    assert_raises(ActionController::RoutingError, "#{verb.upcase} #{url}") do
      Rails.application.routes.recognize_path(url, method: verb)
    end
  end
end

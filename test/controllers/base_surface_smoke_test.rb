# typed: false
# frozen_string_literal: true

require "test_helper"

class BaseSurfaceSmokeTest < ActionDispatch::IntegrationTest
  test "Base app public endpoints respond on the control-plane surface" do
    host = Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
    host! host

    get "/browser?ri=jp", headers: { "Host" => host }

    assert_response :success
    assert_equal "base/app/experience/settings", inertia_component

    get "/health", headers: { "Host" => host }

    assert_response :success

    get "/robots.txt", headers: { "Host" => host }

    assert_response :success
    assert_not_empty response.body

    get "/sitemap.xml", headers: { "Host" => host }

    assert_response :success
    assert_not_empty response.body

    post "/csp-violation-report", headers: { "Host" => host }

    assert_response :success
  end

  test "Base public host family renders the anonymous browser page and has no Home" do
    hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    [
      [hosts.base_service.host, "base/app/experience/settings"],
      [hosts.base_corporate.host, "base/com/experience/settings"],
      [hosts.base_staff.host, "base/org/experience/settings"],
    ].each do |host, component|
      host! host

      get "/browser?ri=jp", headers: { "Host" => host }

      assert_response :success
      assert_equal component, inertia_component

      get "/?ri=jp", headers: { "Host" => host }

      assert_response :not_found, host
    end
  end
end

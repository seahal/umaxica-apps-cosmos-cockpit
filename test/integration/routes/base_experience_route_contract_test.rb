# frozen_string_literal: true

require "test_helper"

class BaseExperienceRouteContractTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  HOSTS = begin
    hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    { app: hosts.base_service.host, com: hosts.base_corporate.host, org: hosts.base_staff.host }
  end.freeze

  ITEMS = %w(calendar clock currency density language motion pagination region screen theme timezone).freeze

  BROWSER_ROUTES = {
    "/browser" => ["browsers", { get: "show" }],
    "/browser/affinity" => ["browser/affinities", { get: "show", delete: "destroy" }],
    "/browser/consent" => ["browser/consents", { get: "show", patch: "update", put: "update", delete: "destroy" }],
    "/browser/consent/edit" => ["browser/consents", { get: "edit" }],
  }.freeze

  test "each Base host serves its own browser resources and guest Experience" do
    HOSTS.each_key do |realm|
      BROWSER_ROUTES.each do |path, (controller, actions)|
        actions.each { |verb, action| assert_surface_route(realm, path, verb, controller, action) }
      end

      assert_experience_routes(realm, "guest")
      assert_unroutable(realm, "/guest", :get)
    end
  end

  test "only App and Org serve identity Experience, notifications and promotional email routes" do
    %i(app org).each do |realm|
      assert_experience_routes(realm, "identity")
      assert_surface_route(realm, "/identity/notification/edit", :get, "identity/notifications", "edit")
      %i(patch put).each do |verb|
        assert_surface_route(realm, "/identity/notification", verb, "identity/notifications", "update")
      end
      assert_surface_route(realm, "/preference/emails/example/edit", :get, "preference/emails", "edit")
      assert_surface_route(realm, "/preference/emails/example", :delete, "preference/emails", "destroy")
      assert_surface_route(realm, "/preference/emails/example", :post, "preference/emails", "create")
    end

    assert_unroutable(:com, "/identity/experience", :get)
    assert_unroutable(:com, "/identity/experience", :delete)
    ITEMS.each do |item|
      assert_unroutable(:com, "/identity/experience/#{item}/edit", :get)
      assert_unroutable(:com, "/identity/experience/#{item}", :patch)
    end
    assert_unroutable(:com, "/identity/notification/edit", :get)
    assert_unroutable(:com, "/identity/notification", :patch)
    assert_unroutable(:com, "/preference/emails/example/edit", :get)
  end

  test "superseded preference paths are absent on each Base host" do
    HOSTS.each_key do |realm|
      assert_unroutable(realm, "/preference", :get)
      assert_unroutable(realm, "/preference/customization/edit", :get)
      assert_unroutable(realm, "/preference/customization", :delete)
      assert_unroutable(realm, "/preference/reset/edit", :get)
      assert_unroutable(realm, "/preference/reset", :delete)
      (ITEMS + %w(cookie notification)).each do |item|
        assert_unroutable(realm, "/preference/#{item}/edit", :get)
        %i(patch put).each { |verb| assert_unroutable(realm, "/preference/#{item}", verb) }
      end
    end
  end

  private

  def assert_experience_routes(realm, namespace)
    path = "/#{namespace}/experience"
    controller = "#{namespace}/experiences"

    assert_surface_route(realm, path, :get, controller, "show")
    assert_surface_route(realm, path, :delete, controller, "destroy")

    ITEMS.each do |item|
      item_controller = "#{namespace}/experience/#{item.pluralize}"

      assert_surface_route(realm, "#{path}/#{item}/edit", :get, item_controller, "edit")
      %i(patch put).each do |verb|
        assert_surface_route(realm, "#{path}/#{item}", verb, item_controller, "update")
      end
    end
  end

  def assert_surface_route(realm, path, verb, controller, action)
    url = "https://#{HOSTS.fetch(realm)}#{path}"
    result = Rails.application.routes.recognize_path(url, method: verb)

    assert_equal(
      { controller: "base/#{realm}/#{controller}", action: }, result.slice(:controller, :action),
      "#{verb.upcase} #{url}",
    )
  end

  def assert_unroutable(realm, path, verb)
    url = "https://#{HOSTS.fetch(realm)}#{path}"

    assert_raises(ActionController::RoutingError, "#{verb.upcase} #{url}") do
      Rails.application.routes.recognize_path(url, method: verb)
    end
  end
end

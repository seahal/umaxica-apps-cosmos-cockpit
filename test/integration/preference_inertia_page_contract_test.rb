# frozen_string_literal: true

require "test_helper"

class PreferenceInertiaPageContractTest < ActionDispatch::IntegrationTest
  ITEMS = %w(calendar clock currency density language motion pagination region screen theme timezone).freeze

  %w(app com org).each do |realm|
    test "Base #{realm} links each guest Experience item and reads it through its own component" do
      host! "base.#{realm}.localhost"
      https!
      get "/guest/experience", params: { ri: "us" }

      assert_response :success
      index = JSON.parse(css_select("script[data-page='app']").sole.text)

      assert_equal "base/#{realm}/experience/settings", index.fetch("component")
      assert_equal "/guest/experience?ri=us", index.fetch("url")
      links = index.dig("props", "screens").pluck("href")
      ITEMS.each do |item|
        href = "/guest/experience/#{item}/edit?ri=us"

        assert_includes links, href
        get href

        assert_response :success
        page = JSON.parse(css_select("script[data-page='app']").sole.text)

        assert_equal "base/#{realm}/experience/settings", page.fetch("component")
        assert_equal "select", page.dig("props", "kind")
        assert_equal "/guest/experience/#{item}?ri=us", page.dig("props", "form", "action")
      end
      assert_includes links, "/browser/consent?ri=us"
      assert_includes links, "/browser/affinity?ri=us"
    end
  end
end

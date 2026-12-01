# frozen_string_literal: true

require "test_helper"

class GlobalRegionCanonicalizationTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  # Base has no Home (retired 2026-12-02), so its anonymous `/browser` page carries the contract.
  ENTRY_PATHS = {
    "base.app.localhost" => "/browser",
    "base.com.localhost" => "/browser",
    "base.org.localhost" => "/browser",
    "tech.org.localhost" => "/",
  }.freeze

  test "Global browser entry pages canonicalize missing region on GET and HEAD" do
    ENTRY_PATHS.each do |host, path|
      host! host
      get path, params: { lx: "en", ct: "dr", marker: "retained" }

      assert_response :found
      destination = URI.parse(response.location)

      assert_equal host, destination.host
      assert_equal path, destination.path
      assert_equal(
        { "ri" => "jp", "lx" => "en", "ct" => "dr", "marker" => "retained" },
        Rack::Utils.parse_nested_query(destination.query),
      )

      head path

      assert_response :found
      assert_empty response.body
      assert_equal "jp", Rack::Utils.parse_nested_query(URI.parse(response.location).query).fetch("ri")
    end
  end

  test "Global browser entry pages normalize invalid region inputs and accept both regions" do
    ENTRY_PATHS.each do |host, path|
      host! host
      ["", "xx", "j", "jpp", "0", ["jp"], { value: "jp" }].each do |invalid|
        get path, params: { ri: invalid }

        assert_response :found
        assert_equal "jp", Rack::Utils.parse_nested_query(URI.parse(response.location).query).fetch("ri")
      end
      %w(jp us).each do |region|
        get path, params: { ri: region }

        assert_response :ok
        assert_nil response.location
      end
    end
  end
end

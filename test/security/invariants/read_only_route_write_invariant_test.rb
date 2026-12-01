# typed: false
# frozen_string_literal: true

require "test_helper"

module Security
  module Invariants
    class ReadOnlyRouteWriteInvariantTest < ActionDispatch::IntegrationTest
      HOSTS = {
        "app" => "base.app.localhost",
        "com" => "base.com.localhost",
        "org" => "base.org.localhost",
      }.freeze

      test "ordinary Base GET and HEAD navigation do not write authentication state" do
        surfaces = {
          "app" => { "/" => :success, "/dashboard" => :see_other },
          "com" => { "/" => :success },
          "org" => { "/" => :success, "/dashboard" => :see_other, "/sign" => :success },
        }

        surfaces.each { |surface, paths| assert_read_only_navigation(surface, paths) }
      end

      test "browser and guest Experience navigation does not persist settings" do
        paths = {
          "/browser" => :success,
          "/browser/consent" => :success,
          "/guest/experience" => :success,
          "/guest/experience/region/edit" => :success,
          "/guest/experience/theme/edit" => :success,
        }

        HOSTS.each_key { |surface| assert_read_only_navigation(surface, paths) }
      end

      private

      def assert_read_only_navigation(surface, paths)
        observed_writes = []

        callback =
          lambda do |_name, _started, _finished, _unique_id, payload|
            sql = payload[:sql].to_s.squish
            next unless sql.match?(/\A(?:INSERT|UPDATE|DELETE)\b/i)
            next if sql.match?(/\A(?:INSERT|UPDATE|DELETE)\s+"?ar_internal_metadata"?\b/i)
            next if sql.match?(/\A(?:INSERT|UPDATE|DELETE)\s+"?schema_migrations"?\b/i)

            observed_writes << sql
          end

        %w(GET HEAD).each do |method_name|
          paths.each do |path, expected_status|
            reset!
            host!(HOSTS.fetch(surface))
            observed_writes.clear

            ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
              if method_name == "GET"
                get("#{path}?ri=jp")
              else
                head "#{path}?ri=jp"
              end
            end

            assert_response expected_status, "#{surface} #{method_name} #{path} response"
            assert_empty observed_writes,
                         "#{surface} #{method_name} #{path} must not persist browser settings or authentication state"
          end
        end
      end
    end
  end
end

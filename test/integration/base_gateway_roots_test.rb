# typed: false
# frozen_string_literal: true

require "test_helper"

class BaseGatewayRootsTest < ActionDispatch::IntegrationTest
  HOSTS = Rails.configuration.x.boot_config.fetch(:hosts)

  test "Base app, com, and org roots use the existing unknown-host response" do
    [HOSTS.base_service.host, HOSTS.base_corporate.host, HOSTS.base_staff.host].each do |host|
      host! host
      get "/"

      assert_response :not_found
      assert_equal({ "error" => "unknown_host" }, response.parsed_body)
    end
  end
end

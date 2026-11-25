# frozen_string_literal: true

require "test_helper"

class BaseSignResponseCacheControlTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  test "framework errors on both Base sign-in realms are not cacheable" do
    https!
    %w(PUBLIC_BASE_SERVICE_URL PUBLIC_BASE_STAFF_URL).each do |key|
      host! ENV.fetch(key)
      %w(/sign /sign/interruption /oidc/callback).each do |path|
        get "#{path}?fixture=1&fixture%5Bx%5D=2", env: { "action_dispatch.show_exceptions" => :all }

        assert_response :bad_request
        assert_equal "no-store", response.headers["Cache-Control"]
      end
    end
    host! ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    get "/ceremony_bindings/fixture/confirmation?fixture=1&fixture%5Bx%5D=2",
        env: { "action_dispatch.show_exceptions" => :all }

    assert_response :bad_request
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "the pre-action Base sign-in CSRF rejection is not cached on either realm" do
    controllers = [Base::App::Sign::EntriesController, Base::Org::Sign::EntriesController]
    previous = controllers.map(&:allow_forgery_protection)
    controllers.each { |controller| controller.allow_forgery_protection = true }
    https!
    %w(PUBLIC_BASE_SERVICE_URL PUBLIC_BASE_STAFF_URL).each do |key|
      host!(ENV.fetch(key))
      post("/sign", env: { "action_dispatch.show_exceptions" => :all })

      assert_response :unprocessable_content
      assert_equal "no-store", response.headers["Cache-Control"]
    end
  ensure
    controllers.zip(previous).each { |controller, protection| controller.allow_forgery_protection = protection }
  end
end

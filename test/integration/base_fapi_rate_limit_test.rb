# frozen_string_literal: true

require "test_helper"

class BaseFapiRateLimitTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  class Counter
    attr_reader :keys

    def initialize(count)
      @count = count
      @keys = []
    end

    def increment(key, _amount, **)
      @keys << key
      @count
    end
  end

  { app: :base_service, org: :base_staff }.each do |realm, configured_host|
    test "Base #{realm} refuses to start or exchange while the shared IP counter is unavailable" do
      host! Rails.configuration.x.boot_config.fetch(:hosts).public_send(configured_host).host
      https!
      store = Counter.new(nil)

      with_rate_limit_counters(store) do
        BaseFapiLoginStartOperation.stub(:new, ->(**) { flunk("unlimited request reached PAR") }) do
          post "/sign", params: { ri: "jp" }

          assert_unavailable_without_session_cookie
        end
        BaseFapiLoginExchangeOperation.stub(:new, ->(**) { flunk("unlimited callback reached exchange") }) do
          get "/oidc/callback", params: { state: "fixture-state", iss: "https://issuer.example.test", code: "fixture-code" }

          assert_unavailable_without_session_cookie
        end
      end

      assert_equal 2, store.keys.length
      assert_equal 1, store.keys.uniq.length
      assert_includes store.keys.first, "base_#{realm}_default_web:default_web"
    end

    test "Base #{realm} still counts each request once against the existing IP window" do
      host! Rails.configuration.x.boot_config.fetch(:hosts).public_send(configured_host).host
      https!
      store = Counter.new(301)

      with_rate_limit_counters(store) do
        get "/sign", params: { ri: "jp" }

        assert_response :too_many_requests
        assert_equal "60", response.headers["Retry-After"]

        post "/sign", params: { ri: "jp" }

        assert_response :too_many_requests
        assert_equal "60", response.headers["Retry-After"]
      end

      assert_equal 2, store.keys.length
      assert_equal 1, store.keys.uniq.length
    end
  end

  private

  def assert_unavailable_without_session_cookie
    assert_response :service_unavailable
    assert_nil response.location
    assert_nil response.headers["Set-Cookie"]
    assert_includes response.headers.fetch("Cache-Control"), "no-store"
    assert_equal "no-referrer", response.headers["Referrer-Policy"]
  end
end

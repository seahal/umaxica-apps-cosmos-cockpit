# frozen_string_literal: true

require "test_helper"

class BaseAppRegistrationCancellationIngressTest < ActionDispatch::IntegrationTest
  test "H5 rejects prefetch, duplicate handoffs and invalid signatures before cancellation" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
    https!

    FeatureFlags.stub(:enabled?, true) do
      ClientRegistrationCancellationCommitter.stub(:call!, ->(**) { flunk("invalid H5 reached cancellation") }) do
        get "/ceremony_bindings/aaaaaaaaaaaaaaaaaaaaaa/confirmation?h=first&h=second"

        assert_response :bad_request

        get "/ceremony_bindings/aaaaaaaaaaaaaaaaaaaaaa/confirmation?h=fixture", headers: { "Sec-Purpose" => "prefetch" }

        assert_response :bad_request

        get "/ceremony_bindings/aaaaaaaaaaaaaaaaaaaaaa/confirmation?h=fixture"

        assert_response :bad_request
        assert_includes response.headers.fetch("Cache-Control"), "no-store"
        assert_nil response.headers["Set-Cookie"]
      end
    end
  end
end

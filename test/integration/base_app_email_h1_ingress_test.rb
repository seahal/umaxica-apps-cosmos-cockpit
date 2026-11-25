# frozen_string_literal: true

require "test_helper"

class BaseAppEmailH1IngressTest < ActionDispatch::IntegrationTest
  test "H1 rejects the old signed-only shape, duplicate parameters and prefetch" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
    https!

    FeatureFlags.stub(:enabled?, true) do
      BaseAppEmailH1Message.stub(:new, ->(**) { flunk("rejected H1 reached cryptographic verification") }) do
        get "/ceremony_bindings/aaaaaaaaaaaaaaaaaaaaaa/confirmation?h=signed-only"

        assert_response :bad_request

        get "/ceremony_bindings/aaaaaaaaaaaaaaaaaaaaaa/confirmation?h=one&h=two&s=signature"

        assert_response :bad_request

        get "/ceremony_bindings/aaaaaaaaaaaaaaaaaaaaaa/confirmation?h=ciphertext&s=signature",
            headers: { "Sec-Purpose" => "prefetch" }

        assert_response :bad_request
        assert_includes response.headers.fetch("Cache-Control"), "no-store"
        assert_nil response.headers["Set-Cookie"]
      end
    end
  end

  test "a verified Jump return redirects to the same registration path without rt" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
    https!
    result = JumpRtReturnVerifier::Result.new(
      success: true, payload: { "src" => "https://peer.example.test", "jti" => SecureRandom.uuid }, error: nil,
    )

    JumpRtReturnVerifier.stub(:call, result) do
      get "/ceremony_bindings/aaaaaaaaaaaaaaaaaaaaaa/confirmation?h=fixture&s=signature&rt=mock-return",
          headers: { "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document" }
    end

    assert_response :see_other
    assert_equal "/ceremony_bindings/aaaaaaaaaaaaaaaaaaaaaa/confirmation?h=fixture&s=signature",
                 URI(response.location).request_uri
  end
end

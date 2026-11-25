# frozen_string_literal: true

require "test_helper"

class BaseAppEmailH1RateLimitTest < ActionDispatch::IntegrationTest
  NAVIGATION = { "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document" }.freeze
  COUNTER_FAILURES = [
    -> { },
    -> { false },
    -> { raise Umaxica::Valkey::Unavailable, "fixture counter detail" },
  ].freeze
  VerifiedEnvelope =
    Data.define(:claims) do
      def verify_and_decrypt(**) = claims
    end

  class Counter
    def initialize(bucket, &answer)
      @bucket = bucket
      @answer = answer
    end

    def increment(key, _amount, **)
      (key.start_with?("base_app_registration_identifier:") == (@bucket == :identifier)) ? @answer.call : 1
    end
  end

  setup do
    host! Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
    https!
  end

  test "an unavailable IP counter stops H1 before reading the envelope" do
    COUNTER_FAILURES.each do |answer|
      with_rate_limit_counters(Counter.new(:ip, &answer)) do
        BaseAppEmailH1Message.stub(:new, ->(**) { flunk("failed IP counter reached H1 verification") }) do
          assert_refused_without_writes(:service_unavailable) do
            get "/ceremony_bindings/aaaaaaaaaaaaaaaaaaaaaa/confirmation?h=envelope&s=signature",
                headers: NAVIGATION
          end
        end
      end
    end
  end

  test "an unavailable identifier counter stops verified H1 before spending the receipt" do
    with_authenticated_h1 do |url|
      COUNTER_FAILURES.each do |answer|
        with_rate_limit_counters(Counter.new(:identifier, &answer)) do
          assert_refused_without_writes(:service_unavailable) { get(url, headers: NAVIGATION) }
        end
      end
    end
  end

  test "a working identifier counter over its limit returns 429 without a registration" do
    with_authenticated_h1 do |url|
      with_rate_limit_counters(Counter.new(:identifier) { 11 }) do
        assert_refused_without_writes(:too_many_requests) { get(url, headers: NAVIGATION) }
        assert_equal "3600", response.headers["Retry-After"]
      end
    end
  end

  private

  def assert_refused_without_writes(status)
    counters = %w(Client.count ClientRegistration.count ClientRegistrationHandoffReceipt.count)
    assert_no_difference(counters) { yield }

    assert_response status
    assert_nil response.location
    assert_nil response.headers["Set-Cookie"]
    assert_includes response.headers.fetch("Cache-Control"), "no-store"
    assert_equal "no-referrer", response.headers["Referrer-Policy"]
    assert_no_match(/fixture counter detail/, response.body)
  end

  def with_authenticated_h1
    now = Time.current.to_i
    ceremony = SecureRandom.urlsafe_base64(32)
    claims = {
      "iss" => ClientRegistrationPeerValue.auth_origin,
      "aud" => ClientRegistrationPeerValue.base_origin,
      "iat" => now,
      "exp" => now + 120,
      "jti" => SecureRandom.uuid,
      "cer" => ceremony,
      "mth" => "email",
      "idf" => "signup@example.test",
      "prf" => now,
      "bdt" => "1990-01-01",
    }
    envelope = VerifiedEnvelope.new(claims:)
    path = "/ceremony_bindings/#{ceremony.byteslice(0, 22)}/confirmation?h=envelope&s=signature"
    FeatureFlags.stub(:enabled?, true) do
      BaseAppEmailH1Message.stub(:new, envelope) { yield path }
    end
  end
end

# frozen_string_literal: true

require "test_helper"

class BaseFapiLoginStartOperationTest < ActiveSupport::TestCase
  test "ordinary start with an active slot preserves the admitted attempt and does not call PAR twice" do
    origin = Oidc::AcmeServiceOrigin.from("https://visa.example.test", default_scheme: "https")
    visa = BaseFapiVisaClient.new(origin:, realm: :app)
    handle = SecureRandom.urlsafe_base64(32)
    digest = RpLoginAttempt.handle_digest!(handle)
    pushed = []
    send_par =
      lambda do |**fields|
        pushed << fields
        "#{origin.origin}/oauth/authorize"
      end

    BaseFapiVisaClient.stub(:new, visa) do
      visa.stub(:push, send_par) do
        operation = BaseFapiLoginStartOperation.new(
          origin:, redirect_uri: "https://base.example.test/oidc/callback", return_path: "/dashboard", prompt: nil,
        )
        accepted = operation.call(handle:)
        winner = RpLoginAttempt.find_by!(handle_digest: digest)
        conflict = operation.call(handle:)

        assert_equal :accepted, accepted.outcome
        assert_equal handle, accepted.handle
        assert_equal :conflict, conflict.outcome
        assert_nil conflict.handle
        assert_equal 1, pushed.size
        assert_equal "pending", winner.reload.status
        assert_equal winner.state_digest, Digest::SHA256.digest(pushed.first.fetch(:state))
      end
    end
  end

  test "unavailable discovery retires an attempt and leaves the same slot available for retry" do
    origin = Oidc::AcmeServiceOrigin.from("https://visa.example.test", default_scheme: "https")
    visa = BaseFapiVisaClient.new(origin:, realm: :app)
    handle = SecureRandom.urlsafe_base64(32)
    digest = RpLoginAttempt.handle_digest!(handle)
    discovery_unavailable =
      lambda do |**|
        raise Oidc::AcmeServiceOrigin::ConfigurationUnavailable
      end

    BaseFapiVisaClient.stub(:new, visa) do
      operation = BaseFapiLoginStartOperation.new(
        origin:, redirect_uri: "https://base.example.test/oidc/callback", return_path: "/dashboard", prompt: nil,
      )
      OidcOpDiscoveryClient.stub(:endpoint, discovery_unavailable) do
        result = operation.call(handle:)

        assert_equal :unavailable, result.outcome
        assert_nil result.location
      end

      assert_equal "failed", RpLoginAttempt.find_by!(handle_digest: digest).status
      visa.stub(:push, "#{origin.origin}/oauth/authorize") do
        assert_equal :accepted, operation.call(handle:).outcome
      end
      assert_equal "pending", RpLoginAttempt.active.find_by!(handle_digest: digest).status
    end
  end

  test "late PAR failure does not terminate the successor of an explicitly restarted attempt" do
    origin = Oidc::AcmeServiceOrigin.from("https://visa.example.test", default_scheme: "https")
    visa = BaseFapiVisaClient.new(origin:, realm: :app)
    handle = SecureRandom.urlsafe_base64(32)
    digest = RpLoginAttempt.handle_digest!(handle)
    BaseFapiVisaClient.stub(:new, visa) do
      operation = BaseFapiLoginStartOperation.new(
        origin:, redirect_uri: "https://base.example.test/oidc/callback", return_path: "/dashboard", prompt: nil,
      )
      original_id = nil
      successor = nil
      send_par =
        lambda do |**_fields|
          next "#{origin.origin}/oauth/authorize" if original_id

          original_id = RpLoginAttempt.active.find_by!(handle_digest: digest).id
          successor = operation.call(handle:, restart_id: original_id)
          raise BaseFapiVisaClient::ExchangeFailed
        end

      visa.stub(:push, send_par) do
        original = operation.call(handle:)

        assert_equal :interrupted, original.outcome
        assert_nil original.handle
        assert_equal :accepted, successor.outcome
        assert_equal "cancelled", RpLoginAttempt.find(original_id).status
        assert_equal "pending", RpLoginAttempt.active.find_by!(handle_digest: digest).status
        assert_equal :conflict, operation.call(handle:, restart_id: original_id).outcome
      end
    end
  end

  test "App and Org admit the same handle independently in their own databases" do
    handle = SecureRandom.urlsafe_base64(32)
    digest = RpLoginAttempt.handle_digest!(handle)

    { app: RpLoginAttempt, org: RpBaseOrgLoginAttempt }.each do |realm, model|
      origin = Oidc::AcmeServiceOrigin.from("https://visa.example.#{realm}", default_scheme: "https")
      visa = BaseFapiVisaClient.new(origin:, realm:)
      BaseFapiVisaClient.stub(:new, visa) do
        operation = BaseFapiLoginStartOperation.new(
          origin:, redirect_uri: "https://base.example.#{realm}/oidc/callback",
          return_path: "/dashboard", prompt: nil, realm:,
        )
        visa.stub(:push, "#{origin.origin}/oauth/authorize") do
          assert_equal :accepted, operation.call(handle:).outcome
          assert_equal :conflict, operation.call(handle:).outcome
        end
      end

      assert_equal origin.origin, model.active.find_by!(handle_digest: digest).issuer
    end
  end
end

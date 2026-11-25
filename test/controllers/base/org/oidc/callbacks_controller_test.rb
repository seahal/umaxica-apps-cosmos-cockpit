# typed: false
# frozen_string_literal: true

require "test_helper"

class BaseOrgOidcCallbackTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  FixedJwksClient =
    Data.define(:key) do
      def lookup(_kid) = OidcOpJwksClient::Lookup.new(status: :found, key:, reason: nil)
    end

  HOSTS = Rails.configuration.x.boot_config.fetch(:hosts)
  BASE_ORG_HOST = HOSTS.base_staff.host
  CLIENT_ID = RpCellBinding.fetch("rp_base_org").client_id
  VISA_ORIGIN = Oidc::AcmeServiceOrigin.from_configured_host(HOSTS.visa_staff.host, default_scheme: "https")
  test "Base Org exchanges the code and sets only the RP session cookie" do
    host!(BASE_ORG_HOST)
    https!
    operator = Operator.create!(
      security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE,
    )
    state = SecureRandom.urlsafe_base64(32)
    handle = SecureRandom.urlsafe_base64(32)
    visa = BaseFapiVisaClient.new(origin: VISA_ORIGIN, realm: :org)
    sender = visa.sender
    attempt = RpBaseOrgLoginAttempt.create!(
      client_id: CLIENT_ID, issuer: VISA_ORIGIN.origin, state_digest: Digest::SHA256.digest(state),
      handle_digest: RpBaseOrgLoginAttempt.handle_digest!(handle), nonce: "org-nonce", verifier: "v" * 43,
      sender_key_version: sender.version, dpop_jkt: sender.thumbprint, return_path: "/dashboard",
      status: "pending", expires_at: RpBaseOrgLoginAttempt.database_now + 30.minutes,
    )
    cookies[BaseFapiSlotCookieValue::NAME] = handle
    signing_key = OpenSSL::PKey::RSA.generate(3072)
    now = Time.current.to_i
    sid = PublicId.generate
    token = JWT.encode(
      {
        iss: VISA_ORIGIN.origin,
        aud: [CLIENT_ID],
        exp: now + 120,
        iat: now,
        nbf: now,
        sub: operator.public_id,
        nonce: attempt.nonce,
        jti: SecureRandom.uuid,
        sid:,
        acr: "aal2",
        amr: ["passkey"],
        auth_time: now,
        typ: "id-token+jwt",
        act: "operator",
      }, signing_key, "PS256", { typ: "id-token+jwt", kid: "base-org-callback-test" },
    )
    refresh = BaseFapiVisaClient::RefreshCredential.new(token: "org-refresh-fixture", expires_at: 5.minutes.from_now)
    redeem =
      lambda do |**fields|
        assert_equal attempt.verifier, fields.fetch(:verifier)
        assert_equal sender, fields.fetch(:sender)
        BaseFapiVisaClient::Redemption.new(id_token: token, refresh_credential: refresh)
      end
    BaseFapiVisaClient.stub(:new, visa) do
      visa.stub(:redeem, redeem) do
        OidcOpDiscoveryClient.stub(:endpoint, "#{VISA_ORIGIN.origin}/.well-known/jwks.json") do
          OidcOpJwksClient.stub(:for_jwks_uri, FixedJwksClient.new(signing_key.public_key)) do
            get("/oidc/callback", params: { state:, iss: VISA_ORIGIN.origin, code: "c" * 43, ri: "jp" })
          end
        end
      end
    end

    assert_response :see_other
    assert_equal "/dashboard", URI.parse(response.location).path
    assert_not_includes response.location, token
    assert_equal "no-store", response.headers.fetch("Cache-Control")
    assert_equal "no-referrer", response.headers.fetch("Referrer-Policy")
    assert_predicate cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE], :present?
    assert_nil cookies[OidcRpBrowserCredentialContract::ACCESS_COOKIE]
    assert_nil cookies[OidcRpBrowserCredentialContract::REFRESH_COOKIE]
    RpBaseOrgRecord.connected_to(role: :writing) do
      assert_equal 1, RpBaseOrgSession.count
      binding = RpBaseOrgOpSessionBinding.includes(:identity_binding).find_by!(sid:)

      assert_equal VISA_ORIGIN.origin, binding.issuer
      assert_equal "org", binding.realm
      assert_equal CLIENT_ID, binding.client_id
      assert_equal operator.public_id, binding.identity_binding.subject
      assert_equal 1, RpBaseOrgConsumedIdTokenJti.count
      assert_equal ["passkey"], RpBaseOrgSessionAuthenticationEvidence.first!.amr
      credential = RpBaseOrgSessionRefreshToken.find_by!(rp_session: RpBaseOrgSession.first!)

      assert_equal refresh.token, credential.refresh_token
      assert_not_equal refresh.token, credential.read_attribute_before_type_cast(:refresh_token)
    end
  end
end

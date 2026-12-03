# frozen_string_literal: true

require "test_helper"
require "jwt"

class Base::App::Api::V0::ClientAuthenticationProofsControllerTest < ActionDispatch::IntegrationTest
  class FakeJwksClient
    def initialize(key)
      @key = key
    end

    def lookup(kid)
      return OidcOpJwksClient::Lookup.new(status: :invalid, key: nil, reason: "unknown_kid") unless
        kid == "test-auth-app"

      OidcOpJwksClient::Lookup.new(status: :found, key: @key, reason: nil)
    end
  end

  class FailingSmtpDelivery
    def code = self

    def deliver_now
      raise Net::SMTPFatalError, "Sensitive SMTP response"
    end
  end

  setup do
    @original_forgery_protection = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    @key = OpenSSL::PKey::RSA.generate(2048)
    @host = URI.parse(ClientRegistrationPeerValue.base_origin).host
    @path = "/api/v0/client-authentication-proof"
  end

  teardown do
    ActionController::Base.allow_forgery_protection = @original_forgery_protection
  end

  test "verifies a signed Access request and returns a signed one-time result" do
    token = request_token
    jwks = FakeJwksClient.new(@key.public_key)

    OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { jwks }) do
      post @path, params: { request_jwt: token }, as: :json, headers: machine_headers
    end

    assert_response :ok
    response_token = response.parsed_body.fetch("response_jwt")
    header = JitSecurityJwtRegistry.parse_header(response_token)
    public_key = JitSecurityJwtKeyring.public_key_for(header.fetch("kid"), issuer_id: "surface:BASE_APP")
    claims, = JWT.decode(
      response_token, public_key, true, algorithms: ["PS256"],
                                        verify_iss: true,
                                        iss: ClientRegistrationPeerValue.base_origin,
                                        verify_aud: true,
                                        aud: ClientRegistrationPeerValue.auth_origin,
                                        required_claims: %w(iss aud iat exp jti request_id operation result),
                                        leeway: 0,
    )

    assert_equal "credential_lookup", claims.fetch("operation")
    assert_equal "not_active", claims.fetch("result")
    assert_equal JWT.decode(token, nil, false).first.fetch("request_id"), claims.fetch("request_id")
  end

  test "signed social exchanges bind the candidate to one provider and never activate it" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    cell = RpCellBinding.fetch("rp_base_app")
    now = RpBaseAppRecord.database_now
    rp_session = seed_rp_cell_session(
      cell:, issuer: rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id)), subject: actor.public_id,
      sid: SecureRandom.uuid, absolute_expires_at: now + 1.hour,
    )
    reference = SecureRandom.urlsafe_base64(32)
    attempt = RpSocialLinkAttempt.create!(
      public_id: PublicId.generate, rp_session:, provider: "google", state: "issued",
      browser_binding_digest: SecureRandom.random_bytes(32), attempt_ref_digest: Digest::SHA256.digest(reference),
      expires_at: now + 10.minutes,
    )
    admission = request_token(operation: "settings_social_link_admission", attributes: { "attempt_ref" => reference })
    candidate = {
      "attempt_ref" => reference,
      "sub" => actor.public_id,
      "provider" => "google",
      "outcome" => "verified",
      "provider_issuer" => "https://accounts.google.com",
      "provider_subject" => "candidate-subject",
      "provider_audience" => "client.apps.googleusercontent.com",
    }

    OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { FakeJwksClient.new(@key.public_key) }) do
      post @path, params: { request_jwt: admission }, as: :json, headers: machine_headers

      assert_response :ok
      admitted = decode_response_claims

      assert_equal "admitted", admitted.fetch("result")
      assert_equal actor.public_id, admitted.fetch("sub")
      assert_equal({ "id" => attempt.public_id, "version" => 1 }, admitted.fetch("flow"))

      post @path, params: { request_jwt: admission }, as: :json, headers: machine_headers

      assert_response :bad_request

      token = request_token(
        operation: "settings_social_link_candidate", attributes: candidate.merge("sub" => PublicId.generate),
      )
      post @path, params: { request_jwt: token }, as: :json, headers: machine_headers

      assert_response :bad_request
      assert_equal "admitted", attempt.reload.state

      result_refs =
        Array.new(2) do
          token = request_token(operation: "settings_social_link_candidate", attributes: candidate)
          post(@path, params: { request_jwt: token }, as: :json, headers: machine_headers)

          assert_response :ok
          accepted = decode_response_claims

          assert_equal "candidate_received", accepted.fetch("result")
          assert_equal({ "id" => attempt.public_id, "version" => 2 }, accepted.fetch("flow"))
          accepted.fetch("result_ref")
        end

      assert_equal 1, result_refs.uniq.size
      assert_equal 1, RpSocialLinkCandidate.where(attempt:).count
      assert_not actor.client_external_identities.exists?

      token = request_token(
        operation: "settings_social_link_candidate",
        attributes: candidate.merge("provider_subject" => "different-subject"),
      )
      post @path, params: { request_jwt: token }, as: :json, headers: machine_headers

      assert_response :bad_request
    end
  end

  test "signed first-method operations bind admission and proof to a method and ceremony" do
    client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    session = seed_rp_browser_session(
      client: OidcClientRegistry.find!("base-app-ww"), actor: client, sid: SecureRandom.uuid,
      absolute_expires_at: 1.hour.from_now,
    )
    references =
      %w(email totp).index_with do |method|
        RpFirstMethodEnrollment.issue(
          actor: client, session:, method:,
          browser_binding: SecureRandom.urlsafe_base64(32),
        )
      end

    OidcOpJwksClient.stub(:for_jwks_uri, FakeJwksClient.new(@key.public_key)) do
      references.each do |method, reference|
        binding = { "attempt_ref" => reference, "cer" => SecureRandom.hex(32) }
        token = request_token(operation: "first_method_admission", attributes: binding.merge("method" => method))
        post @path, params: { request_jwt: token }, as: :json, headers: machine_headers

        assert_response :ok
        assert_equal client.public_id, decode_response_claims.fetch("sub")
        candidate =
          if method == "email"
            { "email" => "verified@example.test" }
          else
            { "totp_seed" => ROTP::Base32.random_base32, "totp_at" => Time.current.to_i.div(30) * 30 }
          end
        attributes = binding.merge(candidate, "sub" => client.public_id)
        operation = "first_#{method}_candidate"
        token = request_token(operation:, attributes: attributes.merge("cer" => SecureRandom.hex(32)))
        post @path, params: { request_jwt: token }, as: :json, headers: machine_headers

        assert_response :bad_request
        token = request_token(operation:, attributes:)
        post @path, params: { request_jwt: token }, as: :json, headers: machine_headers

        assert_response :ok
        assert_match(/\A[0-9a-f]{64}\z/, decode_response_claims.fetch("result_ref"))
      end
    end
  end

  test "signed settings passkey admission and candidate requests share an App attempt" do
    client, passkey, = active_client_with_passkey
    cell = RpCellBinding.fetch("rp_base_app")
    now = RpBaseAppRecord.database_now
    session = seed_rp_cell_session(
      cell:, issuer: rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id)),
      subject: client.public_id, sid: SecureRandom.uuid, absolute_expires_at: now + 1.hour,
    )
    reference = SecureRandom.urlsafe_base64(32)
    enrollment = RpPasskeyEnrollment.create!(
      rp_session: session, public_id: PublicId.generate, client_ref: client.public_id,
      attempt_digest: Digest::SHA256.hexdigest(reference), browser_digest: SecureRandom.hex(32),
      status: "issued", expires_at: now + 10.minutes,
    )
    binding = { "attempt_ref" => reference, "cer" => SecureRandom.hex(32) }
    admission = request_token(operation: "settings_passkey_admission", attributes: binding)
    credential = {
      "sub" => client.public_id,
      "cid" => SecureRandom.urlsafe_base64(32),
      "cpk" => Base64.urlsafe_encode64("new key", padding: false),
      "uh" => client.webauthn_user_handle,
      "cnt" => 0,
      "be" => false,
      "bs" => false,
      "uv" => true,
    }
    candidate = request_token(
      operation: "settings_passkey_candidate",
      attributes: binding.merge(credential).merge("crd" => signed_registration_credential(credential)),
    )
    jwks = FakeJwksClient.new(@key.public_key)

    OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { jwks }) do
      post @path, params: { request_jwt: admission }, as: :json, headers: machine_headers

      assert_response :ok
      response_claims = decode_response_claims

      assert_equal "admitted", response_claims.fetch("result")
      assert_equal [passkey.webauthn_id], response_claims.fetch("excluded_credentials")

      post @path, params: { request_jwt: candidate }, as: :json, headers: machine_headers

      assert_response :ok
      response_claims = decode_response_claims

      assert_equal "candidate_received", response_claims.fetch("result")
      assert_match(/\A[0-9a-f]{64}\z/, response_claims.fetch("result_ref"))
      assert_equal "candidate_received", enrollment.reload.status
      assert_equal 1, client.client_passkeys.count
    end
  end

  test "returns a live credential record only for an active account and credential" do
    client, passkey, credential_record = active_client_with_passkey
    token = request_token(
      operation: "credential_lookup",
      attributes: { "credential_id" => passkey.webauthn_id },
    )
    request_verification = ClientAuthApiRequestVerifier.new(
      token:, jwks_client: FakeJwksClient.new(@key.public_key),
    ).call

    assert_predicate request_verification, :verified?, request_verification.reason
    coordinator_result = nil
    OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { FakeJwksClient.new(@key.public_key) }) do
      coordinator_result = ClientAuthenticationProofCoordinator.call!(token:)
    end

    assert_predicate coordinator_result, :verified?, coordinator_result.reason
    token = request_token(
      operation: "credential_lookup",
      attributes: { "credential_id" => passkey.webauthn_id },
    )

    OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { FakeJwksClient.new(@key.public_key) }) do
      post @path, params: { request_jwt: token }, as: :json, headers: machine_headers
    end

    assert_response :ok
    claims = decode_response_claims

    assert_equal "credential_lookup", claims.fetch("operation")
    assert_equal "credential", claims.fetch("result")
    assert_equal client.public_id, claims.fetch("sub")
    assert_equal credential_record.credential_record_jwt, claims.fetch("credential_record")
    assert_equal passkey.sign_count, claims.fetch("sign_count")
  end

  test "returns signed account eligibility and the current authentication epoch for App admission" do
    client, = active_client_with_passkey
    [client.authentication_epoch, client.authentication_epoch + 1].each do |epoch|
      client.reload.update!(authentication_epoch: epoch)
      token = request_token(operation: "admission_account_status", attributes: { "sub" => client.public_id })
      OidcOpJwksClient.stub(:for_jwks_uri, FakeJwksClient.new(@key.public_key)) do
        post @path, params: { request_jwt: token }, as: :json, headers: machine_headers
      end

      assert_response :ok
      claims = decode_response_claims

      assert_equal "verified", claims.fetch("result")
      assert_equal client.public_id, claims.fetch("sub")
      assert_equal epoch, claims.fetch("authentication_epoch")
      assert_equal JWT.decode(token, nil, false).first.fetch("request_id"), claims.fetch("request_id")
    end

    token = request_token(operation: "admission_account_status", attributes: { "sub" => PublicId.generate })
    OidcOpJwksClient.stub(:for_jwks_uri, FakeJwksClient.new(@key.public_key)) do
      post @path, params: { request_jwt: token }, as: :json, headers: machine_headers
    end

    assert_response :ok
    assert_equal "not_active", decode_response_claims.fetch("result")
  end

  test "step-up account status signs the mode, epoch, and available methods for a passkey-only App client" do
    client, = active_client_with_passkey
    token = request_token(operation: "step_up_account_status", attributes: { "sub" => client.public_id })
    OidcOpJwksClient.stub(:for_jwks_uri, FakeJwksClient.new(@key.public_key)) do
      post(@path, params: { request_jwt: token }, as: :json, headers: machine_headers)
    end

    assert_response :ok
    claims = decode_response_claims

    assert_equal ["verified", client.public_id, client.security_mode_id, client.authentication_epoch],
                 claims.values_at("result", "sub", "security_mode_id", "authentication_epoch")
    assert_equal %w(passkey), claims.fetch("available_methods")
  end

  test "step-up account status signs available verified email and active TOTP for an App client" do
    client, = active_client_with_passkey
    client.with_lock do
      FirstEmailCredentialWriter.call!(
        actor: client, email: "recipient-#{SecureRandom.hex(5)}@example.test", operation_ref: PublicId.generate,
      )
    end
    ClientTotpCredential.create_for_user!(
      user: client, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
    )
    token = request_token(operation: "step_up_account_status", attributes: { "sub" => client.public_id })
    OidcOpJwksClient.stub(:for_jwks_uri, FakeJwksClient.new(@key.public_key)) do
      post(@path, params: { request_jwt: token }, as: :json, headers: machine_headers)
    end

    assert_response :ok
    assert_equal %w(passkey email_otp totp), decode_response_claims.fetch("available_methods")
  end

  test "a first verified email is a usable step-up method and receives one code within the resend window" do
    client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    address = "recipient-#{SecureRandom.hex(5)}@example.test"
    contact =
      client.with_lock do
        FirstEmailCredentialWriter.call!(actor: client, email: address, operation_ref: PublicId.generate)
      end

    assert_equal [:email_otp], StepUpAvailableMethods.call(client.reload, ticket: nil)
    attributes = {
      "sub" => client.public_id,
      "contact_ref" => contact.public_id,
      "transaction_ref" => PublicId.generate,
      "otp_code" => "123456",
    }

    OidcOpJwksClient.stub(:for_jwks_uri, FakeJwksClient.new(@key.public_key)) do
      lookup = request_token(operation: "step_up_email_choices", attributes: { "sub" => client.public_id })
      post(@path, params: { request_jwt: lookup }, as: :json, headers: machine_headers)

      assert_response :ok
      assert_equal [[contact.public_id, "r•••@example.test"]], decode_response_claims.fetch("choices")
      assert_difference("ActionMailer::Base.deliveries.count", 1) do
        %w(delivered not_active).each do |status|
          token = request_token(operation: "step_up_email_deliver", attributes:)
          post(@path, params: { request_jwt: token }, as: :json, headers: machine_headers)

          assert_response :ok
          assert_equal status, decode_response_claims.fetch("result")
        end
      end
    end

    assert_equal [contact.address], ActionMailer::Base.deliveries.last.to
    assert_includes ActionMailer::Base.deliveries.last.body.decoded, "123456"
  end

  test "step-up email returns 503 and logs only the error class when SMTP fails" do
    client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    contact =
      client.with_lock do
        FirstEmailCredentialWriter.call!(
          actor: client, email: "recipient-#{SecureRandom.hex(5)}@example.test", operation_ref: PublicId.generate,
        )
      end
    attributes = {
      "sub" => client.public_id,
      "contact_ref" => contact.public_id,
      "transaction_ref" => PublicId.generate,
      "otp_code" => "123456",
    }
    token = request_token(operation: "step_up_email_deliver", attributes:)
    errors = []

    OidcOpJwksClient.stub(:for_jwks_uri, FakeJwksClient.new(@key.public_key)) do
      Email::App::StepUpMailer.stub(:with, FailingSmtpDelivery.new) do
        Rails.logger.stub(:error, ->(event) { errors << event }) do
          post(@path, params: { request_jwt: token }, as: :json, headers: machine_headers)
        end
      end

      assert_response :service_unavailable
      assert_equal({ "error" => "temporarily_unavailable" }, response.parsed_body)
      assert_equal [
        JitLogEvent.format("base.client_authentication_proof.unavailable", error_class: "Net::SMTPFatalError"),
      ], errors

      post(@path, params: { request_jwt: token }, as: :json, headers: machine_headers)

      assert_response :ok
      assert_equal "not_active", decode_response_claims.fetch("result")
    end
  end

  test "step-up TOTP verifies an owned authenticator only once per time step" do
    client, = active_client_with_passkey
    credential = ClientTotpCredential.create_for_user!(
      user: client, user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
    )
    lookup = request_token(operation: "step_up_totp_choices", attributes: { "sub" => client.public_id })
    OidcOpJwksClient.stub(:for_jwks_uri, FakeJwksClient.new(@key.public_key)) do
      post(@path, params: { request_jwt: lookup }, as: :json, headers: machine_headers)
    end

    assert_response :ok
    assert_equal [[credential.public_id, credential.title.to_s]], decode_response_claims.fetch("choices")

    now = Client.database_now
    otp_code = ROTP::TOTP.new(credential.private_key).at(now)
    attributes = { "sub" => client.public_id, "credential_ref" => credential.public_id, "otp_code" => otp_code }
    OidcOpJwksClient.stub(:for_jwks_uri, FakeJwksClient.new(@key.public_key)) do
      Client.stub(:database_now, now) do
        %w(verified not_active).each do |status|
          token = request_token(operation: "step_up_totp_verify", attributes:)
          post(@path, params: { request_jwt: token }, as: :json, headers: machine_headers)

          assert_response :ok
          assert_equal status, decode_response_claims.fetch("result")
        end
      end
    end

    assert_predicate credential.reload.last_otp_at, :present?
  end

  test "step-up account status uses the Org actor and omits the App epoch" do
    operator = Operator.create!(
      security_mode_id: SecurityModeConfigurable::ADVANCED,
      status_id: OperatorStatus::ACTIVE,
      visibility_id: OperatorVisibility::STAFF,
    )
    origin = ClientRegistrationPeerValue.org_auth_origin
    token = request_token(
      operation: "step_up_account_status", issuer: origin, attributes: { "sub" => operator.public_id },
    )
    OidcOpJwksClient.stub(:for_jwks_uri, FakeJwksClient.new(@key.public_key)) do
      post(@path, params: { request_jwt: token }, as: :json, headers: machine_headers)
    end

    assert_response :ok
    claims = decode_response_claims(audience: origin)

    assert_equal ["verified", operator.public_id, operator.security_mode_id],
                 claims.values_at("result", "sub", "security_mode_id")
    assert_not claims.key?("authentication_epoch")
    assert_not claims.key?("available_methods")
  end

  test "routes the Org issuer to the Org receipt store on the existing URL" do
    origin = ClientRegistrationPeerValue.org_auth_origin
    token = request_token(issuer: origin)
    jwks = FakeJwksClient.new(@key.public_key)

    OidcOpJwksClient.stub(
      :for_jwks_uri, ->(uri) {
                       assert_equal ClientRegistrationPeerValue.org_auth_jwks_uri, uri
                       jwks
                     },
    ) do
      assert_no_difference("ClientAuthenticationProofReceipt.count") do
        assert_difference("OperatorAuthenticationProofReceipt.count", 1) do
          post @path, params: { request_jwt: token }, as: :json, headers: machine_headers
        end
      end
    end

    assert_response :ok
    assert_equal "not_active", decode_response_claims(audience: origin).fetch("result")
  end

  test "telephone registration requires the signed credential for the same pending account" do
    ClientRegistrationCompletionMethod.find_or_create_by!(
      id: ClientRegistrationCompletionMethod::IDS.fetch("telephone"), key: "telephone",
    )
    ClientRegistrationStatus::IDS.each { |id| ClientRegistrationStatus.find_or_create_by!(id:) }
    ceremony_ref = SecureRandom.urlsafe_base64(32)
    browser_digest = SecureRandom.hex(32)
    number = "+8190#{SecureRandom.random_number(10**8).to_s.rjust(8, "0")}"
    start = request_token(
      operation: "registration_start",
      attributes: {
        "mth" => "telephone",
        "idf" => number,
        "bdt" => "1990-01-01",
        "prf" => Time.current.to_i,
        "cer" => ceremony_ref,
        "browser_digest" => browser_digest,
      },
    )
    jwks = FakeJwksClient.new(@key.public_key)
    OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { jwks }) do
      flag_lookup = FeatureFlags.method(:enabled?)
      flag_off =
        ->(name, *args, **options) {
          (name == :app_registration_available) ? false : flag_lookup.call(name, *args, **options)
        }
      flag_on =
        ->(name, *args, **options) {
          (name == :app_registration_available) ? true : flag_lookup.call(name, *args, **options)
        }
      FeatureFlags.stub(:enabled?, flag_off) do
        assert_no_difference "ClientRegistration.count" do
          post @path, params: { request_jwt: start }, as: :json, headers: machine_headers
        end

        assert_response :service_unavailable
      end
      FeatureFlags.stub(:enabled?, flag_on) do
        assert_no_difference ["Client.count", "ClientPasskey.count"] do
          post @path, params: { request_jwt: start }, as: :json, headers: machine_headers
        end
      end

      assert_response :ok
      pending = decode_response_claims

      assert_equal "started", pending.fetch("result")
      ref = pending.fetch("registration_id")
      attributes = {
        "reg" => ref,
        "sub" => ref,
        "mth" => "telephone",
        "cer" => ceremony_ref,
        "browser_digest" => browser_digest,
        "cid" => SecureRandom.urlsafe_base64(32),
        "cpk" => Base64.urlsafe_encode64("test-key", padding: false),
        "uh" => pending.fetch("user_handle"),
        "cal" => 1,
        "cnt" => 0,
        "uv" => true,
        "be" => true,
        "bs" => false,
        "trn" => [],
        "aag" => "00000000-0000-0000-0000-000000000000",
      }
      record = signed_registration_credential(attributes)
      invalid = request_token(
        operation: "registration_credential", attributes: attributes.merge("crd" => record, "uv" => false),
      )
      assert_no_difference ["Client.count", "ClientPasskey.count"] do
        post @path, params: { request_jwt: invalid }, as: :json, headers: machine_headers
      end

      assert_response :bad_request
      valid = request_token(operation: "registration_credential", attributes: attributes.merge("crd" => record))
      assert_difference ["Client.count", "ClientPasskey.count", "ClientPasskeyCredentialRecord.count"] do
        post @path, params: { request_jwt: valid }, as: :json, headers: machine_headers
      end

      assert_response :ok
      result = decode_response_claims

      assert_equal "completed", result.fetch("result")
      assert_equal ref, result.fetch("sub")
      assert_equal 0, result.fetch("authentication_epoch")
      passkey = ClientPasskey.includes(:credential_record).find_by!(webauthn_id: attributes.fetch("cid"))

      assert_equal Digest::SHA256.hexdigest(record), passkey.credential_record.credential_record_digest
    end
  end

  test "signed telephone cancellation releases only the browser-bound pending claim" do
    ClientRegistrationCompletionMethod.find_or_create_by!(
      id: ClientRegistrationCompletionMethod::IDS.fetch("telephone"), key: "telephone",
    )
    ClientRegistrationStatus::IDS.each { |id| ClientRegistrationStatus.find_or_create_by!(id:) }
    ceremony = SecureRandom.urlsafe_base64(32)
    digest = SecureRandom.hex(32)
    claims = {
      "mth" => "telephone",
      "idf" => "+8190#{SecureRandom.random_number(10**8).to_s.rjust(8, "0")}",
      "bdt" => "1990-01-01",
      "exp" => 60.seconds.from_now.to_i,
      "jti" => SecureRandom.uuid,
      "cer" => ceremony,
    }
    registration = ClientRegistrationStartCommitter.call!(
      claims:, browser_secret_digest: nil, new_browser_secret_digest: digest,
    ).registration
    ref = registration.public_id
    attributes = { "reg" => ref, "sub" => ref, "mth" => "telephone", "cer" => ceremony, "browser_digest" => digest }
    jwks = FakeJwksClient.new(@key.public_key)
    OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { jwks }) do
      wrong = request_token(
        operation: "registration_cancellation", attributes: attributes.merge("browser_digest" => SecureRandom.hex(32)),
      )
      post @path, params: { request_jwt: wrong }, as: :json, headers: machine_headers

      assert_response :ok
      assert_equal "conflict", decode_response_claims.fetch("result")
      assert_predicate registration.reload, :pending?

      token = request_token(operation: "registration_cancellation", attributes:)
      post @path, params: { request_jwt: token }, as: :json, headers: machine_headers

      assert_response :ok
      assert_equal "cancelled", decode_response_claims.fetch("result")
      assert_equal ClientRegistrationStatus::CANCELLED, registration.reload.status_id

      post @path, params: { request_jwt: token }, as: :json, headers: machine_headers

      assert_response :ok
      assert_equal "replay", decode_response_claims.fetch("result")
    end
  end

  test "Secret proof consumes only a reissued credential for the finalized identifier" do
    previous_cutoff = ENV["APP_SECRET_SIGN_IN_REISSUE_CUTOFF"]
    credential = client_secret_credentials(:one)
    client = credential.client
    now = Client.database_now
    secret = SecureRandom.base58(32)
    email = "fixture-#{SecureRandom.hex(8)}@example.test"
    ClientEmailStatus.ensure_defaults!
    ClientEmail.create!(
      user: client, address: email, user_email_status_id: ClientEmailStatus::VERIFIED, binding_finalized_at: now,
    )
    ClientSecretCredential.where(id: credential.id).update_all(
      password_digest: Argon2::Password.create(secret), created_at: now - 2.minutes, confirmed_at: now - 1.minute,
    )
    ENV["APP_SECRET_SIGN_IN_REISSUE_CUTOFF"] = (now - 90.seconds).iso8601
    attributes = {
      "identifier" => email, "secret" => secret, "authorization_ref" => PublicId.generate, "ceremony_id" => 123,
    }
    jwks = FakeJwksClient.new(@key.public_key)

    OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { jwks }) do
      legacy_request = request_token(operation: "secret_authentication", attributes:)
      post(@path, params: { request_jwt: legacy_request }, as: :json, headers: machine_headers)

      assert_response :ok
      assert_equal "not_active", decode_response_claims.fetch("result")
      assert_nil credential.reload.consumed_at

      ClientSecretCredential.where(id: credential.id).update_all(created_at: now - 75.seconds)
      wrong_secret_request = request_token(
        operation: "secret_authentication", attributes: attributes.merge("secret" => SecureRandom.base58(32)),
      )
      post(@path, params: { request_jwt: wrong_secret_request }, as: :json, headers: machine_headers)

      assert_response :ok
      assert_equal "not_active", decode_response_claims.fetch("result")
      assert_nil credential.reload.consumed_at

      other_client, = active_client_with_passkey
      released_email = "fixture-#{SecureRandom.hex(8)}@example.test"
      released_contact = ClientEmail.create!(
        user: other_client, address: released_email, user_email_status_id: ClientEmailStatus::VERIFIED,
        binding_finalized_at: Client.database_now,
      )
      mismatched_request = request_token(
        operation: "secret_authentication", attributes: attributes.merge("identifier" => released_email),
      )
      post(@path, params: { request_jwt: mismatched_request }, as: :json, headers: machine_headers)

      assert_response :ok
      assert_equal "not_active", decode_response_claims.fetch("result")
      assert_nil credential.reload.consumed_at

      released_contact.release_binding!
      released_request = request_token(
        operation: "secret_authentication", attributes: attributes.merge("identifier" => released_email),
      )
      post(@path, params: { request_jwt: released_request }, as: :json, headers: machine_headers)

      assert_response :ok
      assert_equal "not_active", decode_response_claims.fetch("result")
      assert_nil credential.reload.consumed_at

      cutoff = ENV.delete("APP_SECRET_SIGN_IN_REISSUE_CUTOFF")
      disabled_request = request_token(operation: "secret_authentication", attributes:)
      post(@path, params: { request_jwt: disabled_request }, as: :json, headers: machine_headers)
      ENV["APP_SECRET_SIGN_IN_REISSUE_CUTOFF"] = cutoff

      assert_response :ok
      assert_equal "not_active", decode_response_claims.fetch("result")
      assert_nil credential.reload.consumed_at

      ClientTelephoneStatus.ensure_defaults!
      telephone = "+8190#{SecureRandom.random_number(100_000_000).to_s.rjust(8, "0")}"
      ClientTelephone.create!(
        user: client, number: telephone, user_identity_telephone_status_id: ClientTelephoneStatus::VERIFIED,
        binding_finalized_at: Client.database_now,
      )
      token = request_token(
        operation: "secret_authentication", attributes: attributes.merge("identifier" => telephone),
      )
      with_rate_limit_counters do
        5.times do
          attempt = request_token(
            operation: "secret_authentication", attributes: attributes.merge("secret" => SecureRandom.base58(32)),
          )
          post(@path, params: { request_jwt: attempt }, as: :json, headers: machine_headers)

          assert_response :ok
          assert_equal "not_active", decode_response_claims.fetch("result")
        end

        assert_nil credential.reload.consumed_at

        post(@path, params: { request_jwt: token }, as: :json, headers: machine_headers)

        assert_response :ok
        claims = decode_response_claims

        assert_equal "verified", claims.fetch("result")
        assert_equal client.public_id, claims.fetch("sub")
        assert_equal client.authentication_epoch, claims.fetch("authentication_epoch")
        assert credential.reload.consumed_at
      end

      [token, request_token(operation: "secret_authentication", attributes:)].each do |replay|
        post(@path, params: { request_jwt: replay }, as: :json, headers: machine_headers)

        assert_response :ok
        assert_equal "not_active", decode_response_claims.fetch("result")
      end
    end
  ensure
    ENV["APP_SECRET_SIGN_IN_REISSUE_CUTOFF"] = previous_cutoff
  end

  test "an email proof must match the effective contact returned by lookup" do
    client, = active_client_with_passkey
    ClientEmailStatus.ensure_defaults!
    email = "fixture-#{SecureRandom.hex(8)}@example.test"
    contact = ClientEmail.create!(
      user: client, address: email, user_email_status_id: ClientEmailStatus::VERIFIED,
      binding_finalized_at: Client.database_now,
    )
    jwks = FakeJwksClient.new(@key.public_key)

    OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { jwks }) do
      lookup = request_token(operation: "email_authentication_lookup", attributes: { "email" => email })
      post @path, params: { request_jwt: lookup }, as: :json, headers: machine_headers

      assert_response :ok
      delivery = decode_response_claims

      assert_equal "deliverable", delivery.fetch("result")
      assert_equal contact.public_id, delivery.fetch("contact_ref")
      assert_not delivery.key?("sub")

      attributes = { "email" => email, "contact_ref" => contact.public_id, "prf" => Time.current.to_i }
      commit = request_token(operation: "email_authentication_commit", attributes:)
      post @path, params: { request_jwt: commit }, as: :json, headers: machine_headers

      assert_response :ok
      result = decode_response_claims

      assert_equal "verified", result.fetch("result")
      assert_equal client.public_id, result.fetch("sub")

      contact.release_binding!
      commit = request_token(operation: "email_authentication_commit", attributes:)
      post @path, params: { request_jwt: commit }, as: :json, headers: machine_headers

      assert_response :ok
      assert_equal "not_active", decode_response_claims.fetch("result")
    end
  end

  { "apple" => "https://appleid.apple.com", "google" => "https://accounts.google.com" }.each do |provider, issuer|
    test "NORMAL authenticates linked #{provider} without contacts and refuses a released binding" do
      client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)

      assert_empty client.client_emails
      assert_empty client.client_telephones
      attributes = {
        "mth" => provider,
        "piss" => issuer,
        "idf" => (provider == "google") ? SecureRandom.random_number(10**20).to_s.rjust(
          21,
          "1",
        ) : "fixture.#{SecureRandom.hex(8)}",
        "paud" => (provider == "google") ? "fixture.apps.googleusercontent.com" : "app.example.registration",
        "prf" => Time.current.to_i,
      }
      identity = ClientExternalIdentity.create!(
        client:, provider:, issuer: attributes.fetch("piss"),
        subject: attributes.fetch("idf"), audience: attributes.fetch("paud"),
        verification_authority: "fixture", verified_at: Time.current,
      )
      token = request_token(operation: "social_authentication", attributes:)
      jwks = FakeJwksClient.new(@key.public_key)

      OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { jwks }) do
        post @path, params: { request_jwt: token }, as: :json, headers: machine_headers

        assert_response :ok
        claims = decode_response_claims

        assert_equal "verified", claims.fetch("result")
        assert_equal client.public_id, claims.fetch("sub")
        assert_equal client.authentication_epoch, claims.fetch("authentication_epoch")
        assert_predicate identity.reload.last_authenticated_at, :present?

        post @path, params: { request_jwt: token }, as: :json, headers: machine_headers

        assert_response :ok
        assert_equal "not_active", decode_response_claims.fetch("result")

        identity.release!
        fresh = request_token(operation: "social_authentication", attributes:)
        post @path, params: { request_jwt: fresh }, as: :json, headers: machine_headers

        assert_response :ok
        denied = decode_response_claims

        assert_equal "not_active", denied.fetch("result")
        assert_not denied.key?("sub")
      end
    end
  end

  test "consumes each credential commit once and advances the live sign count" do
    client, passkey, = active_client_with_passkey(sign_count: 1)
    attributes = {
      "credential_id" => passkey.webauthn_id,
      "sub" => client.public_id,
      "auth_time" => Time.current.to_i,
      "user_verified" => true,
      "user_present" => true,
      "sign_count" => 2,
    }
    token = request_token(operation: "credential_commit", attributes:)
    jwks = FakeJwksClient.new(@key.public_key)
    request_verification = ClientAuthApiRequestVerifier.new(token:, jwks_client: jwks).call

    assert_predicate request_verification, :verified?, request_verification.reason

    OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { jwks }) do
      post @path, params: { request_jwt: token }, as: :json, headers: machine_headers
    end

    assert_response :ok
    claims = decode_response_claims

    assert_equal "verified", claims.fetch("result")
    assert_equal client.public_id, claims.fetch("sub")
    assert_equal client.authentication_epoch, claims.fetch("authentication_epoch")
    assert_equal 2, passkey.reload.sign_count
    assert_equal passkey.last_used_at, passkey.uv_verified_at
    assert_predicate passkey.last_used_at, :present?

    OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { jwks }) do
      post @path, params: { request_jwt: token }, as: :json, headers: machine_headers
    end

    assert_response :ok
    assert_equal "not_active", decode_response_claims.fetch("result")
    assert_equal 2, passkey.reload.sign_count
  end

  test "refuses a credential commit after the account becomes sign-in-ineligible" do
    client, passkey, = active_client_with_passkey(sign_count: 1)
    client.reload

    assert client.update_columns(status_id: ClientStatus::UNVERIFIED_WITH_SIGN_UP)

    assert_equal ClientStatus::UNVERIFIED_WITH_SIGN_UP, client.reload.status_id
    assert_not client.reload.sign_in_allowed?
    token = request_token(
      operation: "credential_commit",
      attributes: {
        "credential_id" => passkey.webauthn_id,
        "sub" => client.public_id,
        "auth_time" => Time.current.to_i,
        "user_verified" => true,
        "user_present" => true,
        "sign_count" => 2,
      },
    )
    jwks = FakeJwksClient.new(@key.public_key)

    OidcOpJwksClient.stub(:for_jwks_uri, ->(_uri) { jwks }) do
      post @path, params: { request_jwt: token }, as: :json, headers: machine_headers
    end

    assert_response :ok
    assert_equal "not_active", decode_response_claims.fetch("result")
    assert_equal 1, passkey.reload.sign_count
    assert_nil passkey.last_used_at
  end

  test "rejects a cross-site browser POST before it can consume an API request" do
    token = request_token
    before_count = ClientAuthenticationProofReceipt.count

    post @path, params: { request_jwt: token }, as: :json,
                headers: machine_headers.merge("Sec-Fetch-Site" => "cross-site", "Origin" => "https://attacker.invalid")

    assert_response :unprocessable_content
    assert_equal before_count, ClientAuthenticationProofReceipt.count
  end

  private

  def signed_registration_credential(attributes)
    JWT.encode(
      {
        "iss" => ClientRegistrationPeerValue.auth_origin,
        "aud" => ClientRegistrationPeerValue.base_origin,
        "iat" => Time.current.to_i,
        "sub" => attributes.fetch("sub"),
        "realm" => "app",
        "credential_id" => attributes.fetch("cid"),
        "public_key" => attributes.fetch("cpk"),
        "user_handle" => attributes.fetch("uh"),
        "backup_eligible" => attributes.fetch("be"),
        "sign_count" => attributes.fetch("cnt"),
        "version" => 1,
      },
      @key, "PS256", { "typ" => ClientAuthCredentialRecordVerifier::TOKEN_TYPE, "kid" => "test-auth-app" },
    )
  end

  def request_token(operation: "credential_lookup", issuer: ClientRegistrationPeerValue.auth_origin,
                    attributes: { "credential_id" => Base64.urlsafe_encode64("unknown-credential", padding: false) })
    now = Time.current.to_i
    JWT.encode(
      {
        "iss" => issuer,
        "aud" => ClientRegistrationPeerValue.base_origin,
        "iat" => now,
        "exp" => now + 60,
        "jti" => SecureRandom.uuid,
        "request_id" => SecureRandom.uuid,
        "operation" => operation,
      }.merge(attributes),
      @key,
      "PS256",
      { "typ" => ClientAuthApiRequestVerifier::TOKEN_TYPE, "kid" => "test-auth-app" },
    )
  end

  def active_client_with_passkey(sign_count: 0)
    client = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    passkey = ClientPasskey.create!(
      user: client,
      webauthn_id: Base64.urlsafe_encode64(SecureRandom.random_bytes(32), padding: false),
      public_key: "test-passkey-public-key",
      description: "Base FAPI test passkey",
      sign_count:,
      backup_eligibility: "ineligible",
      backup_observation: "not_backed_up",
    )
    credential_record = ClientPasskeyCredentialRecord.create!(
      client_passkey: passkey,
      credential_record_jwt: "signed-credential-record-#{SecureRandom.hex(12)}",
      credential_record_digest: Digest::SHA256.hexdigest(SecureRandom.uuid),
      version: 1,
      created_at: Time.current,
    )
    [client, passkey, credential_record]
  end

  def decode_response_claims(audience: ClientRegistrationPeerValue.auth_origin)
    response_token = response.parsed_body.fetch("response_jwt")
    header = JitSecurityJwtRegistry.parse_header(response_token)
    key = JitSecurityJwtKeyring.public_key_for(header.fetch("kid"), issuer_id: "surface:BASE_APP")
    claims, = JWT.decode(
      response_token, key, true,
      algorithms: [JitSecurityJwtJwk::ALGORITHM],
      verify_iss: true,
      iss: ClientRegistrationPeerValue.base_origin,
      verify_aud: true,
      aud: audience,
      required_claims: %w(iss aud iat exp jti request_id operation result),
      leeway: 0,
    )
    claims
  end

  def machine_headers
    {
      "Host" => @host,
      "Accept" => "application/json",
      "Content-Type" => "application/json",
      "Sec-Fetch-Site" => "same-site",
    }
  end
end

# frozen_string_literal: true

require "test_helper"

class BaseAppEmailH3IngressTest < ActionDispatch::IntegrationTest
  test "the retired email H3 POST requires Rails CSRF and returns gone without mutation" do
    original_forgery_protection = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    begin
      host!(Rails.configuration.x.boot_config.fetch(:hosts).base_service.host)
      https!
      fields = { h3_reference: "synthetic-reference", h3_envelope: "synthetic-envelope" }
      path = "/ceremony/aaaaaaaaaaaaaaaaaaaaaa/confirmation"

      get("/browser", params: { ri: "jp" })

      assert_response :success
      csrf_token = css_select("meta[name='csrf-token']").sole["content"]

      BaseAppH3Message.stub(:new, -> { flunk("retired browser request reached H3 verification") }) do
        assert_no_difference ["Client.count", "ClientPasskey.count", "BaseAppEmailH3Completion.count"] do
          post(
            path,
            params: fields,
            headers: { "Origin" => "https://attacker.example", "Sec-Fetch-Site" => "cross-site" },
          )

          assert_response :unprocessable_content

          post(
            path,
            params: fields,
            headers: {
              "Origin" => request.base_url, "Sec-Fetch-Site" => "same-origin", "X-CSRF-Token" => csrf_token,
            },
          )
        end
      end

      assert_response :gone
      assert_includes response.headers.fetch("Cache-Control"), "no-store"
      assert_nil response.headers["Location"]
    ensure
      ActionController::Base.allow_forgery_protection = original_forgery_protection
    end
  end

  test "the historical confirmation GET accepts encrypted email proof and returns a signed H2 through Jump" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
    https!
    ClientRegistrationCompletionMethod.find_or_create_by!(id: 1, key: "email")
    ClientRegistrationStatus::IDS.each { |id| ClientRegistrationStatus.find_or_create_by!(id:) }
    ClientEmailStatus.ensure_defaults!
    recipient_key = OpenSSL::PKey::RSA.generate(3072)
    auth_key = OpenSSL::PKey::RSA.generate(2048)
    ceremony = SecureRandom.urlsafe_base64(32)
    fields = encrypted_email_proof(ceremony, recipient_key.public_key, auth_key)
    path = "/ceremony/#{ceremony.byteslice(0, 22)}/confirmation"
    lookup = OidcOpJwksClient::Lookup.new(status: :found, key: auth_key.public_key, reason: nil)
    jwks = Minitest::Mock.new
    2.times { jwks.expect(:lookup, lookup, ["fixture-auth-key"]) }
    headers = { "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document" }

    FeatureFlags.stub(:enabled?, true) do
      OidcOpJwksClient.stub(:for_jwks_uri, jwks) do
        BaseAppH3DevelopmentKeys.stub(:h1_recipient_private_key, recipient_key) do
          assert_no_difference ["ClientPasskey.count", "BaseAppEmailH3Reference.count", "RpBaseAppSession.count"] do
            assert_difference ["Client.count", "ClientEmail.count", "ClientRegistration.count",
                               "ClientRegistrationCompletion.count",], 1 do
              get path, params: fields, headers: headers
            end

            assert_response :see_other
            assert_match(/__Host-registration=[A-Za-z0-9_-]+/, response.headers.fetch("Set-Cookie"))
            assert_no_difference ["Client.count", "ClientEmail.count", "ClientRegistrationCompletion.count"] do
              get path, params: fields, headers: headers
            end
          end
        end
      end
    end

    assert_response :see_other
    jwks.verify

    gateway = URI.parse(response.location)

    assert_equal URI.parse(Rails.configuration.x.boot_config.fetch(:jump).origin).host, gateway.host
    jump_token = URI.decode_www_form(gateway.query).to_h.fetch("rt")

    assert_operator jump_token.bytesize, :<=, JumpRtIssuer::MAX_TOKEN_LENGTH
    jump_claims, = JWT.decode(jump_token, nil, false)
    answer = URI.parse(jump_claims.fetch("url"))

    assert_equal "/sign/up/guard/email", answer.path
    assert_operator answer.to_s.length, :<=, JumpRtIssuer::MAX_URL_LENGTH

    answer_token = URI.decode_www_form(answer.query).to_h.fetch("h")
    issuer_id = JitSecurityJwtRegistry.surface("BASE_APP").id
    key = JitSecurityJwtKeyring.public_key_for_active(issuer_id)
    claims, = JWT.decode(answer_token, key, true, algorithms: ["PS256"])
    registration = ClientRegistration.find_by!(public_id: claims.fetch("reg"))
    account = Client.find_by!(public_id: claims.fetch("sub"))
    completion = ClientRegistrationCompletion.find_by!(client: account)
    verified_contact = ClientEmail.effective_binding.find_by!(user: account)

    assert_equal "completed", claims.fetch("rsn")
    assert_equal "start", claims.fetch("rto")
    assert_equal "email", claims.fetch("mth")
    assert_equal ceremony, claims.fetch("cer")
    assert_equal completion.public_id, claims.fetch("rcp")
    assert_equal ClientEmailStatus::VERIFIED, verified_contact.user_email_status_id
    assert_equal account.authentication_epoch, claims.fetch("aep")
    assert_not claims.key?("h3_ref")
    assert_predicate registration, :completed?
  end

  test "the registration handoff rejects an invalid encrypted H1 proof without mutation" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
    https!
    path = "/ceremony/#{SecureRandom.urlsafe_base64(32).byteslice(0, 22)}/confirmation"
    headers = { "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document" }

    FeatureFlags.stub(:enabled?, true) do
      assert_no_difference ["Client.count", "ClientEmail.count", "ClientRegistration.count",
                            "ClientRegistrationCompletion.count",] do
        get path, params: { h: "invalid-envelope", s: "invalid-signature" }, headers: headers
      end
    end

    assert_response :bad_request
  end

  test "an encrypted Google H1 creates only the verified provider link and returns the initial epoch" do
    host! Rails.configuration.x.boot_config.fetch(:hosts).base_service.host
    https!
    ClientRegistrationCompletionMethod.find_or_create_by!(id: 3, key: "google")
    ClientRegistrationStatus::IDS.each { |id| ClientRegistrationStatus.find_or_create_by!(id:) }
    recipient_key = OpenSSL::PKey::RSA.generate(3072)
    auth_key = OpenSSL::PKey::RSA.generate(2048)
    ceremony = SecureRandom.urlsafe_base64(32)
    subject = SecureRandom.random_number(10**20).to_s
    google_claims = {
      mth: "google", idf: subject, piss: "https://accounts.google.com", paud: "fixture.apps.googleusercontent.com",
    }
    fields = encrypted_email_proof(ceremony, recipient_key.public_key, auth_key, **google_claims)
    path = "/ceremony/#{ceremony.byteslice(0, 22)}/confirmation"
    lookup = OidcOpJwksClient::Lookup.new(status: :found, key: auth_key.public_key, reason: nil)
    jwks = Minitest::Mock.new
    2.times { jwks.expect(:lookup, lookup, ["fixture-auth-key"]) }
    headers = { "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document" }

    completion_location = nil
    FeatureFlags.stub(:enabled?, true) do
      OidcOpJwksClient.stub(:for_jwks_uri, jwks) do
        BaseAppH3DevelopmentKeys.stub(:h1_recipient_private_key, recipient_key) do
          assert_no_difference ["ClientEmail.count", "ClientPasskey.count", "BaseAppEmailH3Reference.count"] do
            assert_difference ["Client.count", "ClientExternalIdentity.count", "ClientSocialAuditOutbox.count"], 1 do
              get path, params: fields, headers: headers
            end
          end

          assert_response :see_other
          completion_location = response.location
          second_fields = encrypted_email_proof(ceremony, recipient_key.public_key, auth_key, **google_claims)
          assert_no_difference ["Client.count", "ClientExternalIdentity.count"] do
            get path, params: second_fields, headers: headers
          end
        end
      end
    end

    assert_response :see_other
    jwks.verify
    gateway = URI.parse(completion_location)
    jump_token = URI.decode_www_form(gateway.query).to_h.fetch("rt")
    jump_claims, = JWT.decode(jump_token, nil, false)
    answer = URI.parse(jump_claims.fetch("url"))

    assert_equal "/sign/up/guard/google", answer.path
    answer_token = URI.decode_www_form(answer.query).to_h.fetch("h")
    issuer_id = JitSecurityJwtRegistry.surface("BASE_APP").id
    key = JitSecurityJwtKeyring.public_key_for_active(issuer_id)
    claims, = JWT.decode(answer_token, key, true, algorithms: ["PS256"])
    identity = ClientExternalIdentity.preload(:client).find_by!(issuer: google_claims.fetch(:piss), subject:)
    registration = ClientRegistration.find_by!(public_id: claims.fetch("reg"))

    assert_equal "google", identity.provider
    assert_equal "completed", claims.fetch("rsn")
    assert_equal "start", claims.fetch("rto")
    assert_equal 0, claims.fetch("aep")
    assert_equal identity.client.public_id, claims.fetch("sub")
    assert_predicate registration, :completed?
  end

  private

  def encrypted_email_proof(ceremony, recipient_key, auth_key, **overrides)
    now = Time.current.to_i
    claims = {
      iss: ClientRegistrationPeerValue.auth_origin,
      aud: ClientRegistrationPeerValue.base_origin,
      iat: now,
      exp: now + 120,
      jti: SecureRandom.uuid,
      cer: ceremony,
      mth: "email",
      idf: "signup-#{SecureRandom.hex(8)}@example.test",
      prf: now,
      bdt: "1990-01-01",
    }.merge(overrides)
    envelope = encrypt_handoff(JSON.generate(claims), recipient_key, protected_header: BaseAppH3Envelope::H1_PROTECTED)
    header = { alg: "PS256", kid: "fixture-auth-key", typ: BaseAppEmailH1Message::TYPE }
    protected_segment = Base64.urlsafe_encode64(JSON.generate(header), padding: false)
    payload_segment = Base64.urlsafe_encode64(envelope, padding: false)
    signature = auth_key.sign_pss(
      "SHA256", "#{protected_segment}.#{payload_segment}", salt_length: :digest,
                                                           mgf1_hash: "SHA256",
    )
    { h: envelope, s: "#{protected_segment}..#{Base64.urlsafe_encode64(signature, padding: false)}" }
  end

  def encrypt_handoff(signed, recipient_key, protected_header: BaseAppH3Envelope::PROTECTED)
    cipher = OpenSSL::Cipher.new("aes-256-gcm").encrypt
    key = cipher.random_key
    nonce = cipher.random_iv
    cipher.auth_data = protected_header
    encrypted = cipher.update(signed) + cipher.final
    segments = [recipient_key.encrypt(key, BaseAppH3Envelope::OAEP), nonce, encrypted, cipher.auth_tag]
    ([protected_header] + segments.map { |bytes| Base64.urlsafe_encode64(bytes, padding: false) }).join(".")
  end
end

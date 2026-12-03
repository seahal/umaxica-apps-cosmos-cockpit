# typed: false
# frozen_string_literal: true

require "timeout"
require "digest"

class BaseFapiVisaClient
  class ExchangeFailed < StandardError; end

  class Unavailable < ExchangeFailed; end

  class StepUpCodeRefused < ExchangeFailed; end

  class DeadlineExceeded < StandardError; end

  CLIENT_IDS = { app: "base-app-ww", org: "base-org-ww" }.freeze
  HTTP_BUDGET = 5.0
  MAX_BODY_BYTES = 32_768
  PAR_REFERENCE = /\Aurn:ietf:params:oauth:request_uri:[A-Za-z0-9_-]{43}\z/
  STEP_UP_CLAIMS = JSON.generate(
    id_token: {
      acr: { essential: true, value: StepUpEvidenceResolver::STEP_UP_ACR },
      auth_time: { essential: true },
    },
  ).freeze
  NONCE = /\A[A-Za-z0-9_-]{43}\z/
  Sender = Data.define(:version, :thumbprint)
  RefreshCredential =
    Data.define(:token, :expires_at) do
      public

      def inspect = "#<#{self.class.name} [FILTERED]>"

      def to_s = inspect

      def as_json(*) = "[FILTERED]"
    end
  Redemption = Data.define(:id_token, :refresh_credential)
  RefreshResult = Data.define(:outcome, :access_lifetime, :refresh_credential)
  LogoutStatus = Data.define(:active, :outcome)

  def initialize(origin:, realm:)
    unless origin.is_a?(Oidc::AcmeServiceOrigin) && origin.scheme == "https"
      raise ArgumentError, "Base FAPI requires a configured HTTPS Visa origin"
    end

    @origin = origin
    @client_id = CLIENT_IDS.fetch(realm) { raise ArgumentError, "Unknown Base FAPI realm" }
  end

  public

  def sender
    # Hosted signing requires KMS. The configured local keyset is only for development fixtures.
    raise ExchangeFailed, "Base FAPI KMS signing is unavailable" unless Rails.env.local?

    version = JitSecurityJwtKeyring.active_kid
    jwk = public_jwk(version)
    thumbprint = Base64.urlsafe_encode64(Digest::SHA256.digest(JSON.generate(jwk)), padding: false)
    Sender.new(version:, thumbprint:)
  rescue JitSecurityJwtRegistry::ConfigurationError
    raise ExchangeFailed, "Base FAPI signing key is unavailable"
  end

  def push(redirect_uri:, state:, nonce:, challenge:, sender:, prompt:, step_up_expectation: nil)
    if step_up_expectation && prompt != "login"
      raise ArgumentError, "step-up PAR requires prompt=login"
    end

    deadline do
      verify_sender!(sender)
      fields = {
        response_type: "code",
        redirect_uri:,
        scope: "openid",
        state:,
        nonce:,
        code_challenge: challenge,
        code_challenge_method: "S256",
        dpop_jkt: sender.thumbprint,
      }
      fields[:prompt] = prompt if prompt
      fields[:claims] = STEP_UP_CLAIMS if step_up_expectation
      response, body = post(
        @origin.pushed_authorization_request_endpoint,
        fields, step_up_expectation:, check_availability: true,
      )
      verify_sender!(sender)
      reference = body["request_uri"]
      expiry = body["expires_in"]
      unless response.status == 201 && reference.is_a?(String) && PAR_REFERENCE.match?(reference) &&
          expiry.is_a?(Integer) && expiry.between?(1, 60)
        raise ExchangeFailed, "Visa refused the pushed authorization request"
      end

      @origin.authorization_endpoint(query: { client_id: @client_id, request_uri: reference })
    end
  end

  def refresh(refresh_token:, started_at:)
    deadline do
      fields = { grant_type: "refresh_token", refresh_token: }
      response, body = exchange_with_nonce(fields, sender: sender)
      refresh_result(response.status, body, started_at:)
    end
  end

  def logout_status(sid:, state:)
    raise ExchangeFailed, "Visa logout state is invalid" unless state.is_a?(String) && NONCE.match?(state)

    body = session_status(sid:, state:)
    active = body.fetch("active")
    outcome = body["outcome"]
    unless %w(cancelled stopped unknown).include?(outcome) && !(active && outcome == "stopped")
      raise ExchangeFailed, "Visa logout result is indeterminate"
    end

    LogoutStatus.new(active:, outcome:)
  end

  def redeem(code:, redirect_uri:, verifier:, sender:, step_up: false)
    deadline do
      started_at = Time.current
      fields = { grant_type: "authorization_code", code:, redirect_uri:, code_verifier: verifier }
      response, body = exchange_with_nonce(fields, sender:, retained_sender: step_up)
      if step_up && response.status == 400 &&
          %w(invalid_grant invalid_request invalid_dpop_proof).include?(body["error"])
        raise StepUpCodeRefused, "Visa refused the step-up authorization code"
      end

      unless response.status == 200 && body["token_type"] == "DPoP" &&
          body["access_token"].is_a?(String) && body["access_token"].present? &&
          body["id_token"].is_a?(String) && body["id_token"].present?
        raise ExchangeFailed, "Visa refused the authorization code"
      end

      if step_up && @client_id == CLIENT_IDS.fetch(:org) &&
          (body.key?("refresh_token") || body.key?("refresh_token_expires_in"))
        raise ExchangeFailed, "Visa returned a refresh credential for step-up"
      end

      Redemption.new(
        id_token: body.fetch("id_token"), refresh_credential: parse_refresh_credential(body, started_at:),
      )
    end
  end

  def redeem_reservation(code:, redirect_uri:, verifier:, sender:)
    pending_request(:reservation, { code:, redirect_uri:, code_verifier: verifier }, sender:)
  end

  def activate_reservation(reservation:, completion:, revision:, sender:)
    pending_request(:activation, { reservation:, completion:, revision: }, sender:)
  end

  def activation_refresh_credential(response, started_at:)
    parse_refresh_credential(response, started_at:) ||
      raise(ExchangeFailed, "Visa returned no activation refresh credential")
  end

  def cancel_reservation(reservation:, revision:, sender:)
    pending_request(:cancellation, { reservation:, revision: }, sender:)
  end

  def report_reservation_disposition(reservation:, completion:, base_outcome:, receipt:, sender:)
    pending_request(:disposition, { reservation:, completion:, base_outcome:, receipt: }, sender:)
  end

  private

  def pending_request(resource, fields, sender:)
    deadline do
      path = {
        reservation: "/oauth/base_sign_in/reservation",
        activation: "/oauth/base_sign_in/activation",
        cancellation: "/oauth/base_sign_in/cancellation",
        disposition: "/oauth/base_sign_in/disposition",
      }.fetch(resource)
      endpoint = "#{@origin.origin}#{path}"
      verify_sender!(sender)
      key = JitSecurityJwtKeyring.private_key_for(sender.version)
      raise ExchangeFailed, "Base FAPI private signing key is unavailable" unless key

      claims = { jti: SecureRandom.uuid, iat: Time.current.to_i, htm: "POST", htu: endpoint }
      proof = JWT.encode(claims, key, "PS256", { typ: "dpop+jwt", jwk: public_jwk(sender.version) })
      response, body = post(endpoint, fields, headers: { "DPoP" => proof }, assertion_header: true)
      verify_sender!(sender)
      raise Unavailable, "Visa pending decision is unavailable" if response.status.between?(500, 599)
      raise ExchangeFailed, "Visa pending request was refused" unless response.status.between?(200, 299)

      body
    end
  end

  def refresh_result(status, body, started_at:)
    if status == 400 && body["error"] == "invalid_grant"
      return RefreshResult.new(outcome: :invalid_grant, access_lifetime: nil, refresh_credential: nil)
    end

    if status == 401 && body["error"] == "invalid_client"
      Rails.logger.error(JitLogEvent.format("oidc.base_fapi.refresh_invalid_client", client_id: @client_id))
    end

    lifetime = body["expires_in"]
    unless status == 200 && body["token_type"] == "DPoP" && body["access_token"].is_a?(String) &&
        body["access_token"].present? && lifetime.is_a?(Integer) &&
        lifetime.between?(1, SecurityTokenLifetimes::OIDC_ACCESS_JWT_TTL.to_i)
      raise ExchangeFailed, "Visa refresh could not be completed"
    end

    RefreshResult.new(
      outcome: :renewed, access_lifetime: lifetime, refresh_credential: parse_refresh_credential(body, started_at:),
    )
  end

  def exchange_with_nonce(fields, sender:, retained_sender: false)
    response, body = token_request(fields, sender:, nonce: nil, retained_sender:)
    if response.status == 400 && body["error"] == "use_dpop_nonce"
      nonce = response.headers["DPoP-Nonce"]
      raise ExchangeFailed, "Visa DPoP nonce is invalid" unless nonce.is_a?(String) && NONCE.match?(nonce)

      response, body = token_request(fields, sender:, nonce:, retained_sender:)
    end
    verify_sender!(sender) unless retained_sender
    [response, body]
  end

  def parse_refresh_credential(body, started_at:)
    return unless body.key?("refresh_token") || body.key?("refresh_token_expires_in")

    token = body["refresh_token"]
    lifetime = body["refresh_token_expires_in"]
    unless token.is_a?(String) && token.ascii_only? && token.match?(/\A[!-~]+\z/) &&
        lifetime.is_a?(Integer) && lifetime.between?(1, SecurityTokenLifetimes::CLIENT_REFRESH_TOKEN_TTL.to_i)
      raise ExchangeFailed, "Visa returned invalid refresh token metadata"
    end

    RefreshCredential.new(token:, expires_at: started_at + lifetime.seconds)
  end

  def session_status(**fields)
    deadline do
      response, body = post(@origin.session_status_endpoint, fields)
      return body if response.status == 200 && [true, false].include?(body["active"])

      raise ExchangeFailed, "Visa session status is indeterminate"
    end
  end

  def public_jwk(version)
    key = JitSecurityJwtKeyring.public_key_for(version)
    unless key.is_a?(OpenSSL::PKey::RSA) && key.n.num_bits >= JitSecurityJwtJwk::MIN_RSA_MODULUS_BITS
      raise ExchangeFailed, "Base FAPI public signing key is unavailable"
    end

    JWT::JWK.new(key).export.stringify_keys.slice("e", "kty", "n").sort.to_h
  end

  def verify_sender!(expected)
    raise ExchangeFailed, "Base FAPI signing key has changed" unless expected == sender
  end

  def token_request(fields, sender:, nonce:, retained_sender:)
    if retained_sender
      raise ExchangeFailed, "Base FAPI KMS signing is unavailable" unless Rails.env.local?

      jwk = public_jwk(sender.version)
      thumbprint = Base64.urlsafe_encode64(Digest::SHA256.digest(JSON.generate(jwk)), padding: false)
      raise ExchangeFailed, "Base FAPI sender binding is invalid" unless thumbprint == sender.thumbprint
    else
      verify_sender!(sender)
      jwk = public_jwk(sender.version)
    end
    endpoint = @origin.token_endpoint
    key = JitSecurityJwtKeyring.private_key_for(sender.version)
    raise ExchangeFailed, "Base FAPI private signing key is unavailable" unless key

    claims = { jti: SecureRandom.uuid, iat: Time.current.to_i, htm: "POST", htu: endpoint }
    claims[:nonce] = nonce if nonce
    proof = JWT.encode(claims, key, "PS256", { typ: "dpop+jwt", jwk: })
    post(endpoint, fields, headers: { "DPoP" => proof })
  end

  def post(endpoint, fields, headers: {}, step_up_expectation: nil, check_availability: false, assertion_header: false)
    assertion = OidcClientAssertionJwt.issue(client_id: @client_id, issuer_origin: @origin, step_up_expectation:)
    raise ExchangeFailed, "Base FAPI client assertion is unavailable" if assertion.blank?

    destination = OutboundHttp::LocalBackChannel.url(endpoint)
    connection = OutboundHttp::Connection.build(
      url: destination, open_timeout: HTTP_BUDGET, read_timeout: HTTP_BUDGET, write_timeout: HTTP_BUDGET,
      require_https: OutboundHttp::LocalBackChannel.require_https?(destination),
    )
    form = fields.merge(client_id: @client_id)
    if assertion_header
      headers = headers.merge("X-Client-Assertion" => assertion, "Content-Type" => "application/json")
      form = JSON.generate(form)
    else
      form = form.merge(client_assertion_type: OidcClientAssertionJwt::ASSERTION_TYPE, client_assertion: assertion)
    end
    body = +""
    response =
      connection.post(destination, form, headers) do |request|
        request.options.on_data =
          lambda do |chunk, length, _environment|
            raise ExchangeFailed, "Visa response is too large" if length > MAX_BODY_BYTES

            body << chunk
          end
      end
    Rails.logger.info(JitLogEvent.format("oidc.base_fapi.visa_response", status: response.status))
    if check_availability && (response.status == 429 || response.status.between?(500, 599))
      raise Unavailable, "Visa could not start authorization"
    end

    raw_body = body.empty? ? response.body : body
    unless raw_body.is_a?(String) && raw_body.bytesize <= MAX_BODY_BYTES
      raise ExchangeFailed, "Visa response is invalid"
    end

    payload = JSON.parse(raw_body)
    raise ExchangeFailed, "Visa response is invalid" unless payload.is_a?(Hash)

    [response, payload]
  end

  def deadline(&)
    Timeout.timeout(HTTP_BUDGET, DeadlineExceeded, &)
  rescue DeadlineExceeded, Faraday::ConnectionFailed, Faraday::TimeoutError,
         Faraday::SSLError, Oidc::AcmeServiceOrigin::ConfigurationUnavailable => e
    Rails.logger.warn(JitLogEvent.format("oidc.base_fapi.visa_unavailable", error_class: e.class.name))
    raise Unavailable, "Visa could not be reached"
  rescue Faraday::Error, JSON::ParserError, TypeError, JWT::EncodeError,
         JitSecurityJwtRegistry::ConfigurationError, OutboundHttp::Connection::InsecureEndpointError => e
    Rails.logger.warn(JitLogEvent.format("oidc.base_fapi.visa_unavailable", error_class: e.class.name))
    raise ExchangeFailed, "Visa exchange could not be completed"
  end
end

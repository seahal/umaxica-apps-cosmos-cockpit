# frozen_string_literal: true

require "uri"

module ObservabilityRedactor
  module_function

  REDACTED = "[FILTERED]"
  SENSITIVE_KEY_PATTERN =
    /
      \A
      (?:.*)
      (?:
        email|uid|token|rt|jwt|authorization|cookie|set-cookie|session(?:_id)?|
        code|state|nonce|verifier|challenge|dpop|otp|totp|hotp|passw|password|secret|
        private_key|client_secret|sign_up_flow_ref|attempt_ref|result_ref|provider_subject|
        link_challenge|link_handoff|refresh_token|access_token|id_token|
        query_string|request_uri|original_url|
        url|redirect_uri|return_to|return_url|telephone|birthdate|ssn|cvv|cvc|
        pem|certificate|jwk|jwks|keyset|recovery_code|h3_envelope|h3_reference|
        credential|credential_id|logout_intent_proof|salt|crypt|remote_addr|
        client_ip|real_ip|ip_address|connecting_ip|request_id|turnstile_response|
        cf_turnstile_response|entry_ref|binding_ref|confirmation_ref|transaction_ref|
        restart_of|toggle_ref|previous_state|sid|result|session_id|
        auth_ceremony_session_ref|auth_email_otp_generation|sign_up_otp_counter|
        contact_ceremony_transaction_ref|contact_otp_counter|smtp_password|aws_ses_smtp_password|
        db\.statement|db\.query|enduser\.id|exception\.message|exception\.stacktrace|_key
      )
      (?:.*)
      \z
    /ix.freeze
  SENSITIVE_HEADER_KEYS = %w(
    authorization cookie set_cookie x_csrf_token x_request_id http_x_request_id
    forwarded http_forwarded x_forwarded_for http_x_forwarded_for
    x_forwarded_host http_x_forwarded_host x_forwarded_port http_x_forwarded_port
    x_forwarded_proto http_x_forwarded_proto x_forwarded_scheme http_x_forwarded_scheme
    x_forwarded_ssl http_x_forwarded_ssl cf_connecting_ip http_cf_connecting_ip
    client_ip http_client_ip remote_addr x_real_ip http_x_real_ip
    dpop dpop_proof
  ).freeze
  # Keys whose values are a fixed internal vocabulary, although their names match the pattern above.
  NON_SENSITIVE_KEYS = %w(
    event_uuid reason_code error_code state_before state_after authentication_state
  ).freeze
  SENSITIVE_STRING_PATTERNS = [
    /\bBearer\s+[a-z0-9._~+\-\/=]+/i,
    /\beyJ[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+\b/,
    /\b(?:access_token|refresh_token|id_token|token|secret|password|otp|totp|recovery_code)\s*[:=]\s*[^\s,;]+/i,
  ].freeze
  SENSITIVE_ASSIGNMENT_PATTERN = /
    (?<![a-z0-9_.-])
    ["']?([a-z_][a-z0-9_.-]*)["']?
    (\s*[:=]\s*)
    ["']?([^"'\s,;]+)["']?
  /ix.freeze
  SAFE_OBSERVABILITY_KEY_PATTERN = /
    \A
    (?:.*_)?
    (?:digest(?:12)?|length|parts)
    \z
  /ix.freeze

  def scrub(value)
    case value
    when Hash
      value.each_with_object({}) do |(key, inner), result|
        result[key] = scrub_entry(key, inner)
      end
    when Array
      value.map { |inner| scrub(inner) }
    when String
      scrub_string(value)
    else
      value
    end
  end

  def scrub_entry(key, value)
    if url_like_key?(key)
      scrub_url(value)
    elsif sensitive_key?(key)
      REDACTED
    else
      scrub(value)
    end
  end

  def sensitive_key?(key)
    normalized = normalize_key(key)
    return false if NON_SENSITIVE_KEYS.include?(normalized)
    return false if SAFE_OBSERVABILITY_KEY_PATTERN.match?(normalized)

    SENSITIVE_KEY_PATTERN.match?(normalized) || SENSITIVE_HEADER_KEYS.include?(normalized)
  end

  def url_like_key?(key)
    %w(url uri request_uri original_url redirect_uri return_to return_url).include?(normalize_key(key))
  end

  def scrub_url(value)
    return REDACTED if value.nil?

    uri = URI.parse(value.to_s)
    return REDACTED unless uri.is_a?(URI::HTTP)

    port = uri.port
    default_port = (uri.scheme == "https") ? 443 : 80
    host = uri.host.to_s.downcase
    base = "#{uri.scheme.downcase}://#{host}"
    base += ":#{port}" if port && port != default_port
    base += scrub_path(uri.path.to_s.presence || "/")
    base
  rescue URI::InvalidURIError
    REDACTED
  end

  def scrub_path(path)
    return nil if path.nil?

    path.to_s.sub(
      %r{\A(/(?:ceremony|ceremony_bindings)/)[^/?#]+(/confirmation)(/[^?#]*)?(?:[?#].*)?\z},
      '\\1[FILTERED]\\2\\3',
    )
  end

  def scrub_string(value)
    return scrub_url(value) if value.match?(/\Ahttps?:\/\//i)

    scrubbed =
      SENSITIVE_STRING_PATTERNS.reduce(value) do |current, pattern|
        current.gsub(pattern, REDACTED)
      end
    scrubbed.gsub(SENSITIVE_ASSIGNMENT_PATTERN) do |match|
      captures = Regexp.last_match
      key = captures[1]
      separator = captures[2]
      sensitive_key?(key) ? "#{key}#{separator}#{REDACTED}" : match
    end
  end

  def normalize_key(key)
    key.to_s.tr("-", "_").downcase
  end

  private_class_method :scrub_entry, :url_like_key?, :scrub_string, :normalize_key
end

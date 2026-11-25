# frozen_string_literal: true

require "json"
require "timeout"
require "uri"

class OidcOpDiscoveryClient
  class TimeoutError < StandardError; end

  ENDPOINTS = %w(authorization_endpoint pushed_authorization_request_endpoint token_endpoint jwks_uri
                 end_session_endpoint).freeze
  OPTIONAL_ENDPOINTS = %w(revocation_endpoint).freeze
  CACHE = ActiveSupport::Cache::MemoryStore.new(size: 256.kilobytes, expires_in: 5.minutes)
  HTTP_TIMEOUT = 1.second
  MAX_DOCUMENT_BYTES = 64.kilobytes

  def self.endpoint(issuer:, name:)
    unless ENDPOINTS.include?(name) || OPTIONAL_ENDPOINTS.include?(name)
      raise ArgumentError, "unsupported OP discovery member"
    end

    CACHE.fetch(issuer) { new(issuer).fetch }.fetch(name) do
      raise Oidc::AcmeServiceOrigin::ConfigurationUnavailable, "Visa discovery endpoint is unavailable"
    end
  end

  public_class_method :endpoint

  def initialize(issuer)
    @issuer = issuer
  end

  public

  def fetch
    expected = URI.parse(@issuer)
    unavailable! unless expected.is_a?(URI::HTTPS)

    url = "#{@issuer}/.well-known/openid-configuration"
    connection = OutboundHttp::Connection.build(
      url:, open_timeout: HTTP_TIMEOUT.to_f, read_timeout: HTTP_TIMEOUT.to_f, require_https: true,
    )
    body = +""
    response =
      Timeout.timeout(HTTP_TIMEOUT.to_f, TimeoutError) do
        connection.get(url) do |request|
          request.options.on_data =
            lambda do |chunk, length, _environment|
              unavailable! if length > MAX_DOCUMENT_BYTES

              body << chunk
            end
        end
      end
    body = response.body if body.empty?
    unavailable! unless response.status == 200 && body.is_a?(String) && body.bytesize <= MAX_DOCUMENT_BYTES

    document = JSON.parse(body)
    unavailable! unless document.is_a?(Hash) && document["issuer"] == @issuer

    endpoints = ENDPOINTS + OPTIONAL_ENDPOINTS.select { |key| document.key?(key) }
    endpoints.index_with { |key| validated_endpoint(document[key], expected) }
  rescue JSON::ParserError, URI::InvalidURIError, TimeoutError,
         OutboundHttp::Connection::InsecureEndpointError, *OutboundHttp::Connection::NETWORK_ERRORS
    unavailable!
  end

  private

  def validated_endpoint(value, issuer)
    unavailable! unless value.is_a?(String)

    uri = URI.parse(value)
    unavailable! unless uri.is_a?(URI::HTTPS) && uri.host&.casecmp?(issuer.host) && uri.port == issuer.port &&
      uri.userinfo.nil? && uri.query.nil? && uri.fragment.nil? && !uri.path.empty?

    value
  end

  def unavailable!
    raise Oidc::AcmeServiceOrigin::ConfigurationUnavailable, "Visa discovery is unavailable or invalid"
  end
end

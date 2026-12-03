# typed: false
# frozen_string_literal: true

class BaseSignInActivationVerifier
  PURPOSE = "base-sign-in-activation+jwt"
  MAX_BYTES = 8192
  MAX_LIFETIME = 30.minutes.to_i

  def initialize(origin:, client_id:, completion:, sender:)
    @origin = origin
    @client_id = client_id
    @completion = completion
    @sender = sender
  end

  public

  def call(response)
    return unless response["outcome"] == "activated" && response["reservation"] == @completion.reservation_public_id &&
      response["completion"] == @completion.public_id

    token = response["evidence"]
    return unless token.is_a?(String) && token.bytesize.between?(1, MAX_BYTES)

    _, header = JWT.decode(token, nil, false)
    return unless header["typ"] == PURPOSE && header["alg"] == "PS256" &&
      header["kid"].is_a?(String) && header["kid"].present? &&
      (header.keys & %w(crit jku jwk x5u x5c zip)).empty?

    lookup = OidcOpJwksClient.for_jwks_uri(@origin.jwks_uri).lookup(header.fetch("kid"))
    return unless lookup.found?

    claims, = JWT.decode(token, lookup.key, true, algorithm: "PS256", verify_expiration: true)
    claims if bound_claims?(claims) && valid_times?(claims)
  rescue JWT::DecodeError, ArgumentError, TypeError
    nil
  end

  private

  def bound_claims?(claims)
    claims["typ"] == PURPOSE && claims["iss"] == @origin.origin && claims["aud"] == [@client_id] &&
      claims["sub"] == @completion.subject_ref && claims["reservation"] == @completion.reservation_public_id &&
      claims["completion"] == @completion.public_id && claims["cnf"] == { "jkt" => @sender.thumbprint } &&
      %w(sid jti acr).all? { |field| claims[field].is_a?(String) && claims[field].present? } &&
      claims["amr"].is_a?(Array) && claims["amr"].present? &&
      claims["amr"].all? { |value| value.is_a?(String) && value.present? }
  end

  def valid_times?(claims)
    issued = claims["iat"]
    expiry = claims["exp"]
    authenticated = claims["auth_time"]
    return false unless [issued, expiry, authenticated].all?(Integer)

    now = Time.current
    authenticated.positive? && authenticated <= issued && issued <= now.to_i + 30 &&
      now < @completion.deadline_at && issued < expiry && expiry - issued <= MAX_LIFETIME
  end
end

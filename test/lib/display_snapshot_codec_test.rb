# frozen_string_literal: true

require "test_helper"

class DisplaySnapshotCodecTest < ActiveSupport::TestCase
  self.fixture_table_names = []
  OTHER_KEY = OpenSSL::PKey::RSA.generate(2048)
  CREATED_AT = 1_000

  def test_signed_projection_is_valid_at_issuance_and_until_one_second_before_expiry
    values = { "region" => "us", "theme" => "dark" }
    token = DisplaySnapshotCodec.encode(values, realm: :app, now: CREATED_AT)

    [1_000, 1_001, 1_299].each do |now|
      assert_equal values, DisplaySnapshotCodec.decode(token, realm: :app, now:)
    end
    [999, 1_300, 1_301].each do |now|
      assert_nil DisplaySnapshotCodec.decode(token, realm: :app, now:)
    end
  end

  def test_each_realm_accepts_only_its_own_projection
    { app: :org, com: :app, org: :com }.each do |realm, other_realm|
      values = { "theme" => "dark" }
      token = DisplaySnapshotCodec.encode(values, realm:, now: CREATED_AT)

      assert_equal values, DisplaySnapshotCodec.decode(token, realm:, now: CREATED_AT)
      assert_nil DisplaySnapshotCodec.decode(token, realm: other_realm, now: CREATED_AT)
    end
  end

  def test_writer_rejects_fields_that_carry_consent_notifications_or_identity
    %w(consent web_push actor_id).each do |forbidden_field|
      values = { forbidden_field => "enabled" }

      assert_raises(ArgumentError) do
        DisplaySnapshotCodec.encode(values, realm: :app, now: CREATED_AT)
      end
    end
  end

  def test_reader_rejects_other_purposes_invalid_signatures_and_malformed_input
    token = DisplaySnapshotCodec.encode({ "theme" => "dark" }, realm: :app, now: CREATED_AT)
    claims, header = JWT.decode(token, nil, false)
    key = JitSecurityJwtKeyring.private_key_for_active
    unrelated = JWT.encode(claims, key, "PS256", header.merge("typ" => "at+jwt"))
    wrong_signature = JWT.encode(claims, OTHER_KEY, "PS256", header)
    wrong_algorithm = JWT.encode(claims, key, "RS256", header.except("alg"))
    signed_private_field = JWT.encode(claims.merge("sub" => "owner"), key, "PS256", header)
    expired_window = JWT.encode(claims.merge("exp" => 1_301), key, "PS256", header)
    wrong_issuer = JWT.encode(claims.merge("iss" => "https://www.umaxica.org"), key, "PS256", header)
    wrong_audience = JWT.encode(claims.merge("aud" => "another-reader"), key, "PS256", header)
    malformed = [nil, "", ".", "!", ("a" * 3071), ("a" * 3072), ("a" * 3073)]

    [unrelated, wrong_signature, wrong_algorithm, signed_private_field, expired_window, wrong_issuer, wrong_audience,
     *malformed,].each do |input|
      assert_nil DisplaySnapshotCodec.decode(input, realm: :app, now: CREATED_AT)
    end
  end

  def test_shared_key_snapshot_cannot_authorize_other_governance_token_purposes
    token = DisplaySnapshotCodec.encode({ "theme" => "dark" }, realm: :app, now: Time.current)
    header = JitSecurityJwtKeyring.parse_header(token)

    assert_equal JitSecurityJwtKeyring.active_kid, header.fetch("kid")
    assert_equal "umaxica-display-snapshot+jwt", header.fetch("typ")
    assert_equal "PS256", header.fetch("alg")
    assert_nil SecurityJwtAuthAccessTokenCodec.decode(token, host: "www.umaxica.app", resource_type: "client")
    assert_nil SecurityJwtPreferenceTokenCodec.decode(token, host: "www.umaxica.app")
    assert_not OidcStateJwt.verify(client_id: "base-app-ww", token:).valid?
    assert_not SecurityJwtJumpRtTokenCodec.valid_header?(header)
    authority = BaseApiAuthorityTokenVerifier.call(
      token:, expected_client_id: "base-app-ww", expected_audience_resource_type: "client",
    )

    assert_not authority.authenticated?
    assert_raises(SocialLinkStartMessageValue::Invalid) do
      SocialLinkStartMessageValue.verify(
        token, type: SocialLinkStartMessageValue::CHALLENGE_TYPE, issuer: "https://www.umaxica.app",
               audience: "urn:umaxica:display-snapshot-reader:app",
               key_lookup: ->(kid) { JitSecurityJwtKeyring.public_key_for(kid) },
      )
    end
  end

  def test_jump_decoder_rejects_a_foreign_type_even_with_valid_jump_claims_and_signature
    now = Time.current
    issuer = "https://www.umaxica.app"
    audience = "https://jump.umaxica.net"
    claims = SecurityJwtJumpRtTokenCodec.build_issue_payload(
      issuer:, audience:, normalized_url: issuer, dst: "internal", ttl: 60, now:, jti: SecureRandom.uuid,
    )
    token = JitSecurityJwtKeyring.encode(claims, typ: DisplaySnapshotCodec::TYPE)
    key = JitSecurityJwtKeyring.public_key_for_active

    assert_raises(JWT::DecodeError) do
      SecurityJwtJumpRtTokenCodec.decode_with_key(token:, key:, issuer:, audience:, leeway: 0)
    end
  end

  def test_missing_expired_and_malformed_projection_produce_default_display
    token = DisplaySnapshotCodec.encode({ "theme" => "dark" }, realm: :app, now: CREATED_AT)

    [nil, token, "invalid"].each do |input|
      values = DisplaySnapshotCodec.decode(input, realm: :app, now: 1_300)
      display = DisplaySnapshotResolver.call(snapshot: values, query: {})

      assert_equal ["jp", "ja", "system", "Asia/Tokyo"], display.values_at("region", "language", "theme", "timezone")
    end
  end

  def test_valid_request_context_overlays_projection_and_region_seeds_only_unset_language
    values = { "region" => "us", "language" => "en", "theme" => "dark", "timezone" => "America/Denver" }
    token = DisplaySnapshotCodec.encode(values, realm: :org, now: CREATED_AT)
    snapshot = DisplaySnapshotCodec.decode(token, realm: :org, now: CREATED_AT)

    display = DisplaySnapshotResolver.call(snapshot:, query: { "ri" => "jp", "ct" => "li", "tz" => "utc" })

    assert_equal ["jp", "en", "light", "Etc/UTC"], display.values_at("region", "language", "theme", "timezone")
    display = DisplaySnapshotResolver.call(snapshot:, query: { "ri" => "US", "lx" => "JA" })

    assert_equal ["us", "ja", "dark", "America/Denver"], display.values_at("region", "language", "theme", "timezone")
    display = DisplaySnapshotResolver.call(snapshot: { "region" => "us" }, query: { "ri" => "jp" })

    assert_equal ["jp", "ja"], display.values_at("region", "language")
  end
end

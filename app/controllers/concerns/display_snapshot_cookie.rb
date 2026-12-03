# typed: false
# frozen_string_literal: true

module DisplaySnapshotCookie
  extend ActiveSupport::Concern

  NAME = "__Secure-display-snapshot"
  ATTRIBUTES = { secure: true, httponly: true, same_site: :lax, path: "/" }.freeze

  private

  def write_display_snapshot!(realm:, values:)
    options = display_snapshot_cookie_options(realm)
    now = Time.current
    value = DisplaySnapshotCodec.encode(values, realm:, now:)
    prevent_display_snapshot_caching
    cookies[NAME] = options.merge(value:, expires: now + DisplaySnapshotCodec::TTL_SECONDS)
  end

  def clear_display_snapshot!(realm:)
    return unless cookies[NAME]

    prevent_display_snapshot_caching
    cookies.delete(NAME, **display_snapshot_cookie_options(realm))
  end

  def read_display_snapshot(realm:)
    token = cookies[NAME]
    return if token.blank?

    display_snapshot_cookie_options(realm)
    DisplaySnapshotCodec.decode(token, realm:, now: Time.current)
  end

  def prevent_display_snapshot_caching
    directives = response.get_header("Cache-Control").to_s.split(",").map(&:strip)
    response.set_header("Cache-Control", "private, no-store") unless directives.include?("no-store")
  end

  def display_snapshot_cookie_options(realm)
    realm = realm.to_s
    domain = DisplaySnapshotCodec::DOMAINS.fetch(realm)
    return ATTRIBUTES.merge(domain:) if request.host == domain || request.host.end_with?(".#{domain}")

    if Rails.env.local? && request.host.end_with?(".#{realm}.localhost")
      return ATTRIBUTES.merge(domain: "#{realm}.localhost")
    end

    raise ArgumentError, "Display Snapshot host is outside its realm"
  end
end

# typed: false
# frozen_string_literal: true

require "test_helper"

# The footer year is rendered from Time.zone, so it is only correct if every
# surface resolves the timezone preference the same way. The clock is pinned to
# an instant where the two zones disagree about the year, which is the only time
# of day this can actually be observed. America/New_York is the far zone rather
# than Etc/UTC because the container's zoneinfo resolves UTC to the same offset
# as Asia/Tokyo, which would make the assertion pass without proving anything.
class CopyrightYearTimezoneTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  NEW_YEAR_STRADDLE = Time.utc(2026, 12, 31, 20, 0, 0) # 2026 in New York, 2027 in Tokyo

  SURFACES = begin
    hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    {
      "base_app" => hosts.base_service.host,
      "base_org" => hosts.base_staff.host,
      "base_com" => hosts.base_corporate.host,
    }
  end.freeze

  setup do
    https!
  end

  SURFACES.each do |surface, host|
    test "#{surface} renders the copyright year in the requested timezone" do
      host!(host)

      travel_to(NEW_YEAR_STRADDLE) do
        get "/guest/experience", params: { ri: "jp", tz: "america/new_york" }

        assert_response :success
        assert_equal "2026", rendered_copyright_year

        get "/guest/experience", params: { ri: "jp", tz: "asia/tokyo" }

        assert_response :success
        assert_equal "2027", rendered_copyright_year
      end
    end

    test "#{surface} ignores an unknown tz value rather than failing" do
      host!(host)

      travel_to(NEW_YEAR_STRADDLE) do
        get "/guest/experience", params: { ri: "jp", tz: "Invalid/Zone" }

        follow_redirect! while response.redirect?

        assert_response :success
        assert_equal "2027", rendered_copyright_year
      end
    end
  end

  test "the request time zone does not leak into the next request" do
    host!(SURFACES.fetch("base_app"))
    original = Time.zone.name

    get "/guest/experience", params: { ri: "jp", tz: "america/new_york" }

    assert_response :success
    assert_equal original, Time.zone.name
  end

  private

  def rendered_copyright_year
    response.body[/\u00a9 (\d{4})/, 1]
  end
end

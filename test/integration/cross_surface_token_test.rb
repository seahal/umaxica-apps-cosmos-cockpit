# frozen_string_literal: true

require "test_helper"

class CrossSurfaceTokenTest < ActionDispatch::IntegrationTest
  self.fixture_table_names = []

  SURFACES = begin
    hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    [
      [hosts.base_service.host, AppBrowserConsent, hosts.base_staff.host],
      [hosts.base_staff.host, OrgBrowserConsent, hosts.base_corporate.host],
      [hosts.base_corporate.host, ComBrowserConsent, hosts.base_service.host],
    ]
  end.freeze

  SURFACES.each do |owner_host, owner_model, other_host|
    test "a valid consent reference for #{owner_host} cannot suppress the banner on #{other_host}" do
      reference = SecureRandom.urlsafe_base64(32, false)
      owner_model.create!(
        host: owner_host, reference_digest: Digest::SHA256.digest(reference),
        consented: true, functional: true, performant: true, targetable: true,
        policy_version: BaseExperienceContext::CONSENT_POLICY_VERSION,
        decided_at: Time.current, expires_at: 1.day.from_now,
      )
      supplied_reference = { "Cookie" => "__Host-consent=#{reference}", "Accept" => "application/json" }
      https!
      host! owner_host
      get "/api/v0/browser/consent", headers: supplied_reference

      assert_response :ok
      assert_not response.parsed_body.fetch("show_banner")

      host! other_host
      get "/api/v0/browser/consent", headers: supplied_reference

      assert_response :ok
      assert response.parsed_body.fetch("show_banner")
    end
  end
end

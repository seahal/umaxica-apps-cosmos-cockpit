# frozen_string_literal: true

require "test_helper"

# adr/governance-in-request-authorization.md: Base pages moved off the self-call relay authorize and
# read in the browser request. Each migrated page is listed here so a relay client cannot return.
class BaseInRequestAuthorizationInvariantTest < ActiveSupport::TestCase
  IN_REQUEST_PATHS = %w(
    app/controllers/base/app/accounts_controller.rb
    app/controllers/base/app/organizations_controller.rb
    app/controllers/base/org/accounts_controller.rb
    app/controllers/base/org/organizations_controller.rb
  ).freeze
  SELF_CALL_CLIENTS = /\b(?:Faraday|Net::HTTP|OutboundHttp::Connection|AvatarAuthorityClient|MembershipAuthorityClient|OrgAdminAuthorityClient|BaseMembershipRelay|OrgAdminRelay|OrgOwnerPageRelay|BaseApiAuthorityTokenIssuer)\b/

  test "Base account and organization directory pages use no Governance self-call client" do
    IN_REQUEST_PATHS.each do |path|
      assert_no_match SELF_CALL_CLIENTS, Rails.root.join(path).read, path
    end
  end
end

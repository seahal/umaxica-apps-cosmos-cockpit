# frozen_string_literal: true

require "test_helper"

class Base::App::Organizations::MembershipsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    @client = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    @bootstrap = BaseSelectorBootstrapAuthority.call(surface: :app, principal: @client)
    @membership = PersonaMembership.find_by!(persona_id: @bootstrap.account.id, enterprise_id: @bootstrap.collective.id)
    @organization = @bootstrap.collective.public_id
    @headers = as_user_headers(@client, host: @host)
  end

  test "anonymous membership access redirects to neutral sign without starting an OP workflow" do
    get base_app_organization_memberships_url(@organization, ri: "jp", host: @host), headers: host_headers(@host)

    assert_response :see_other
    assert_equal "/sign", URI.parse(response.location).path
  end

  test "membership list and detail show the organization and unit without an outbound connection" do
    refuse_connection = ->(**) { raise RuntimeError, "Governance must not call itself over HTTP" }

    OutboundHttp::Connection.stub(:build, refuse_connection) do
      get base_app_organization_memberships_url(@organization, ri: "jp", host: @host), headers: @headers

      assert_response :success
      assert_includes response.headers["Cache-Control"], "no-store"
      assert_equal @bootstrap.collective.name, inertia_props.fetch("body")
      assert_equal [@membership.enterprise_unit.name], inertia_props.fetch("entries").pluck("label")
      assert_not inertia_props.key?("create_action")

      get base_app_organization_membership_url(@organization, @membership.id, ri: "jp", host: @host), headers: @headers

      assert_response :success
      assert_includes response.headers["Cache-Control"], "no-store"
      assert_equal @membership.enterprise_unit.name, inertia_props.fetch("title")
      assert_includes inertia_props.fetch("body"), @bootstrap.collective.name
      assert_not inertia_props.key?("action_link")
    end
  end

  test "the membership detail does not resolve a record from another organization" do
    other = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    foreign = BaseSelectorBootstrapAuthority.call(surface: :app, principal: other)
    foreign_membership = foreign.collective.persona_memberships.find_by!(persona: foreign.account)

    get base_app_organization_membership_url(@organization, foreign_membership.id, host: @host), headers: @headers

    assert_response :not_found
  end

  test "unsupported membership writes preserve Governance-owned rows" do
    original = @membership.reload.attributes
    count = PersonaMembership.count

    post base_app_organization_memberships_url(@organization, ri: "jp", host: @host), headers: @headers

    assert_response :unprocessable_content
    patch base_app_organization_membership_url(@organization, @membership.id, ri: "jp", host: @host), headers: @headers

    assert_response :unprocessable_content
    delete base_app_organization_membership_url(@organization, @membership.id, ri: "jp", host: @host), headers: @headers

    assert_response :no_content
    assert_equal count, PersonaMembership.count
    assert_equal original, @membership.reload.attributes
  end
end

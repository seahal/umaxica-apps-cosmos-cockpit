# frozen_string_literal: true

require "test_helper"

class BaseZenithIdentityResolverTest < ActiveSupport::TestCase
  self.fixture_table_names = []

  setup do
    [ClientStatus, ClientMfaStatus, ClientVisibility,
     OperatorStatus, OperatorMfaStatus, OperatorVisibility,].each(&:ensure_defaults!)
    ClientSecurityMode.find_or_create_by!(id: ClientSecurityMode::NORMAL)
    ClientSecurityMode.find_or_create_by!(id: ClientSecurityMode::ADVANCED)
    OperatorSecurityMode.find_or_create_by!(id: OperatorSecurityMode::NORMAL)
    OperatorSecurityMode.find_or_create_by!(id: OperatorSecurityMode::ADVANCED)
  end

  test "Base APP resolves the canonical Client from the verified base-cell identity" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    state = authenticated_state(surface: :app, actor:)

    resolved = BaseZenithIdentityResolver.call(access_state: state, surface: :app)

    assert_instance_of Client, resolved
    assert_equal actor.public_id, resolved.public_id
    assert_not_same state.resource, resolved
  end

  test "Base APP resolves a Visa-issued FAPI identity binding with the canonical public subject" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    configuration = BaseZenithIdentityResolver::SURFACES.fetch(:app)
    issuer = "https://visa.umaxica.app"
    subject = actor.public_id
    enrollment = seed_rp_cell_session(
      cell: configuration.fetch(:cell), issuer:, subject:, sid: SecureRandom.uuid,
      absolute_expires_at: 1.hour.from_now,
    )
    state = authenticated_state_for_enrollment(
      cell: configuration.fetch(:cell), enrollment:, subject:, issuer:,
    )

    resolved = BaseZenithIdentityResolver.call(access_state: state, surface: :app)

    assert_equal actor.public_id, resolved.public_id
    assert_not_same state.resource, resolved
  end

  test "Base ORG resolves the canonical Operator from the verified base-cell identity" do
    actor = Operator.create!(security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE)
    state = authenticated_state(surface: :org, actor:)

    resolved = BaseZenithIdentityResolver.call(access_state: state, surface: :org)

    assert_instance_of Operator, resolved
    assert_equal actor.public_id, resolved.public_id
    assert_not_same state.resource, resolved
  end

  test "a claimed subject changed after local authentication is refused" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    state = authenticated_state(surface: :app, actor:)
    mismatched = state.with(payload: state.payload.merge("sub" => "cli_someone-else"))

    assert_raises(ActiveRecord::RecordNotFound) do
      BaseZenithIdentityResolver.call(access_state: mismatched, surface: :app)
    end
  end

  test "Base Org resolves a plain FAPI subject with the canonical Operator ID format" do
    actor = Operator.create!(security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE)
    state = authenticated_state(surface: :org, actor:, subject: actor.public_id)

    assert_equal actor, BaseZenithIdentityResolver.call(access_state: state, surface: :org)
  end

  test "a local identity from another RP cell is refused" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    cell = RpCellBinding.fetch("rp_tech_org")
    subject = OidcSubject.for(actor, resource_type: "client")
    enrollment = seed_rp_cell_session(
      cell:, issuer: OidcIssuer.for_resource_type("client"), subject:, sid: SecureRandom.uuid,
      absolute_expires_at: 1.hour.from_now,
    )
    state = authenticated_state_for_enrollment(
      cell:, enrollment:, subject:, issuer: OidcIssuer.for_resource_type("client"),
    )

    assert_raises(ActiveRecord::RecordNotFound) do
      BaseZenithIdentityResolver.call(access_state: state, surface: :app)
    end
  end

  test "a suspended canonical account is refused after its identity was authenticated" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    state = authenticated_state(surface: :app, actor:)
    actor.update!(deactivated_at: Time.current)

    assert_raises(ActiveRecord::RecordNotFound) do
      BaseZenithIdentityResolver.call(access_state: state, surface: :app)
    end
  end

  test "an already-authenticated Base APP session is refused immediately after an administrative lock" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    operator = Operator.create!(security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE)
    state = authenticated_state(surface: :app, actor:)

    assert_raises(AccessOpDataUnavailableError) do
      AdministrativeAccessLock.lock!(account: actor, operator:, reason_code: "security_incident")
    end

    assert_raises(BaseZenithIdentityResolver::LoginBlocked) do
      BaseZenithIdentityResolver.call(access_state: state, surface: :app)
    end
  end

  test "an already-issued internal API token is refused after an administrative lock" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    operator = Operator.create!(security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE)
    cell = RpCellBinding.fetch("rp_base_app")
    issuer = rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id))
    subject = OidcSubject.for(actor, resource_type: "client")
    session = seed_rp_cell_session(
      cell:, issuer:, subject:, sid: SecureRandom.uuid, absolute_expires_at: 1.hour.from_now,
    )
    session.update!(visa_status_valid_until: 300.seconds.from_now)
    token = BaseApiAuthorityTokenIssuer.issue(rp_session: session)

    assert_raises(AccessOpDataUnavailableError) do
      AdministrativeAccessLock.lock!(account: actor, operator:, reason_code: "security_incident")
    end

    verified_token = BaseApiAuthorityTokenVerifier.call(
      token:, expected_client_id: cell.client_id, expected_audience_resource_type: "client",
    )

    assert_predicate verified_token, :authenticated?

    access_state = authenticated_state_for_enrollment(
      cell:, enrollment: verified_token.session, subject:, issuer:,
    )
    access_state = access_state.with(
      resource: verified_token.principal,
      payload: verified_token.authentication_payload,
    )

    assert_raises(BaseZenithIdentityResolver::LoginBlocked) do
      BaseZenithIdentityResolver.call(access_state:, surface: :app)
    end
  end

  test "a retained Base session honors the administrative token cutoff below, at, and above its boundary" do
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    state = authenticated_state(surface: :app, actor:)
    cutoff = Time.current.change(usec: 0) - 2.seconds
    actor.update!(token_valid_after_at: cutoff)

    stale_state = state.with(payload: state.payload.merge("iat" => cutoff.to_i - 1))
    assert_raises(BaseZenithIdentityResolver::LoginBlocked) do
      BaseZenithIdentityResolver.call(access_state: stale_state, surface: :app)
    end

    at_cutoff_state = state.with(payload: state.payload.merge("iat" => cutoff.to_i))
    resolved_at_cutoff = BaseZenithIdentityResolver.call(access_state: at_cutoff_state, surface: :app)

    assert_equal actor.public_id, resolved_at_cutoff.public_id

    newer_state = state.with(payload: state.payload.merge("iat" => cutoff.to_i + 1))
    resolved_newer = BaseZenithIdentityResolver.call(access_state: newer_state, surface: :app)

    assert_equal actor.public_id, resolved_newer.public_id

    missing_issue_time = state.with(payload: state.payload.except("iat"))
    assert_raises(BaseZenithIdentityResolver::LoginBlocked) do
      BaseZenithIdentityResolver.call(access_state: missing_issue_time, surface: :app)
    end
  end

  test "an unsupported surface or unauthenticated state is refused" do
    assert_raises(KeyError) do
      BaseZenithIdentityResolver.call(access_state: nil, surface: :core)
    end
    assert_raises(ActiveRecord::RecordNotFound) do
      BaseZenithIdentityResolver.call(
        access_state: BrowserRpAuthentication::AccessState.new(
          status: :missing, resource: nil, rp_session: nil, payload: nil, security_context: nil,
        ),
        surface: :app,
      )
    end
  end

  private

  def authenticated_state(surface:, actor:, subject: nil)
    configuration = BaseZenithIdentityResolver::SURFACES.fetch(surface)
    resource_type = configuration.fetch(:resource_type)
    cell = configuration.fetch(:cell)
    issuer = OidcIssuer.for_resource_type(resource_type)
    subject ||= OidcSubject.for(actor, resource_type:)
    enrollment = seed_rp_cell_session(
      cell:, issuer:, subject:, sid: SecureRandom.uuid, absolute_expires_at: 1.hour.from_now,
    )

    authenticated_state_for_enrollment(cell:, enrollment:, subject:, issuer:)
  end

  def authenticated_state_for_enrollment(cell:, enrollment:, subject:, issuer:)
    anchor = enrollment.op_session_binding
    BrowserRpAuthentication::AccessState.new(
      status: :valid,
      resource: enrollment.op_session_binding.identity_binding.principal,
      rp_session: enrollment,
      payload: {
        "iss" => issuer,
        "aud" => [cell.client_id],
        "sub" => subject,
        "sid" => anchor.sid,
        "client_id" => cell.client_id,
      },
      security_context: nil,
    )
  end
end

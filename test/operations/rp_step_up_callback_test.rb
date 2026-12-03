# frozen_string_literal: true

require "test_helper"
require_relative "../support/outbound_http_stub"

class RpStepUpCallbackTest < ActionDispatch::IntegrationTest
  include OutboundHttpStub
  include RpCellSessionHelper

  self.fixture_table_names = []

  uses_transaction(
    "test_App_Secret_screen_reserves_presents_once_confirms_renames_and_revokes_with_Access_Step-Up",
    "test_App_Secret_reservation_rejects_full_capacity_and_limits_the_sixth_create_request",
  )

  test "app MFA challenge success signs out the initiating browser session" do
    entry, issuer, rp_session, claims, = prepare_http_flow("app")
    refresh = RpBaseAppSessionRefreshToken.create!(
      rp_session:, refresh_token: "existing-rp-refresh-fixture", refresh_expires_at: 1.hour.from_now,
    )
    fields = {}
    stubs = visa_http_stubs(issuer, claims, fields, cancel: false, timeout: false)

    as_rp_cell(entry.cell.client_id) do
      stub_outbound_http(stubs) do
        assert_http_start(fields, "/identity/mfa/challenge")
        get(
          "/verification/oidc/callback",
          params: { ri: "jp", code: "c" * 43, iss: issuer, state: fields.fetch("state") },
        )

        assert_response :see_other
        assert_equal "/sign", URI(response.location).path
        assert_nil cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE].presence
        follow_redirect!

        assert_response :ok
        assert_select 'meta[name="base-app-session-change"][content="signed_out"]'
      end
    end
    stubs.verify_stubbed_calls

    assert_predicate rp_session.reload.revoked_at, :present?
    assert_not RpBaseAppSessionRefreshToken.exists?(refresh.id)
  end

  test "app MFA challenge cancellation preserves the initiating browser session" do
    entry, issuer, rp_session, claims, = prepare_http_flow("app")
    fields = {}
    stubs = visa_http_stubs(issuer, claims, fields, cancel: true, timeout: false)

    as_rp_cell(entry.cell.client_id) do
      stub_outbound_http(stubs) do
        return_target = "/identity/mfa/challenge"

        assert_http_start(fields, return_target)
        get(
          "/verification/oidc/callback",
          params: { ri: "jp", error: "access_denied", iss: issuer, state: fields.fetch("state") },
        )

        assert_response :see_other
        assert_equal return_target, URI(response.location).path
        assert_equal rp_session.public_id, cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      end
    end
    stubs.verify_stubbed_calls

    assert_nil rp_session.reload.revoked_at
    assert_not RpBaseAppSessionStepUpEvidence.exists?(rp_session:)
  end

  %w(login_required invalid_grant invalid_id_token).each do |failure|
    test "app MFA challenge preserves the old session after #{failure}" do
      entry, issuer, rp_session, claims, = prepare_http_flow("app")
      refresh = RpBaseAppSessionRefreshToken.create!(
        rp_session:, refresh_token: "existing-rp-refresh-fixture", refresh_expires_at: 1.hour.from_now,
      )
      fields = {}
      stubs = mfa_failure_stubs(issuer, claims, fields, failure)

      as_rp_cell(entry.cell.client_id) do
        stub_outbound_http(stubs) do
          assert_http_start(fields, "/identity/mfa/challenge")
          params = { ri: "jp", iss: issuer, state: fields.fetch("state") }
          outcome = (failure == "login_required") ? { error: failure } : { code: "c" * 43 }
          get("/verification/oidc/callback", params: params.merge(outcome))

          assert_response((failure == "login_required") ? :unauthorized : :conflict)
          assert_equal rp_session.public_id, cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
        end
      end
      stubs.verify_stubbed_calls

      assert_nil rp_session.reload.revoked_at
      assert_equal "existing-rp-refresh-fixture", refresh.reload.refresh_token
      assert_not RpBaseAppSessionStepUpEvidence.exists?(rp_session:)
    end
  end

  test "normal App step-up refuses a missing replacement credential and preserves the active session" do
    entry, issuer, rp_session, claims, return_target = prepare_http_flow("app")
    refresh = RpBaseAppSessionRefreshToken.create!(
      rp_session:, refresh_token: "existing-rp-refresh-fixture", refresh_expires_at: 1.hour.from_now,
    )
    fields = {}
    stubs = visa_http_stubs(issuer, claims, fields, cancel: false, timeout: false, issue_refresh: false)

    as_rp_cell(entry.cell.client_id) do
      stub_outbound_http(stubs) do
        assert_http_start(fields, return_target)
        get(
          "/verification/oidc/callback",
          params: { ri: "jp", code: "c" * 43, iss: issuer, state: fields.fetch("state") },
        )

        assert_response :conflict
        assert_equal rp_session.public_id, cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      end
    end
    stubs.verify_stubbed_calls

    assert_nil rp_session.reload.revoked_at
    assert_equal "existing-rp-refresh-fixture", refresh.reload.refresh_token
    assert_not RpBaseAppSessionStepUpEvidence.exists?(rp_session:)
  end

  # rubocop:disable Minitest/MultipleAssertions -- One continuous browser session exercises the complete issuance.
  test "App Secret screen reserves presents once confirms renames and revokes with Access Step-Up" do
    entry, issuer, original, claims, = prepare_http_flow("app")
    actor = Client.find_by!(public_id: claims.fetch(:sub))
    actor.client_emails.create!(
      address: "#{actor.public_id}@example.com", user_email_status_id: ClientEmailStatus::VERIFIED,
      binding_finalized_at: Client.database_now,
    )

    document = { "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document" }
    unverified_session = nil
    as_rp_cell(entry.cell.client_id) do
      complete_secret_screen_step_up(issuer, claims, new_base_app_secret_path(ri: "jp"))

      get(new_base_app_secret_path(ri: "jp"))

      assert_response :ok
      operation_id = inertia_props.fetch("operation_id")
      create_params = { operation_id: }
      assert_no_difference "ClientSecretIssuance.count" do
        post(base_app_secrets_path(ri: "jp"), params: create_params, headers: document)

        assert_response :see_other
        assert_equal "/verification", URI(response.location).path
      end

      complete_secret_screen_step_up(
        issuer, claims, new_base_app_secret_path(ri: "jp"),
        scope: "settings_secret_credential",
      )
      get(response.location, params: { ri: "jp" })

      assert_response :ok
      assert_equal operation_id, inertia_props.fetch("operation_id")
      post(base_app_secrets_path(ri: "jp"), params: create_params, headers: document)

      assert_response :see_other
      issuance = ClientSecretIssuance.find_by!(client: actor, origin_operation_id: operation_id)
      issuance_path = base_app_secret_issuance_path(issuance.public_id, ri: "jp")
      presentation_path = base_app_secret_issuance_presentation_path(issuance.public_id, ri: "jp")

      assert_equal URI(issuance_path).path, URI(response.location).path
      get(response.location, params: { ri: "jp" })

      assert_response :ok
      assert_equal "pending_presentation", inertia_props.fetch("state")
      post(presentation_path, headers: document)

      assert_response :see_other
      complete_secret_screen_step_up(issuer, claims, issuance_path, scope: "settings_secret_credential")
      post(presentation_path, headers: document)

      assert_response :ok
      assert_includes response.headers.fetch("Cache-Control"), "no-store"
      assert_select "[data-secret-value] code", count: 1
      raw = css_select("[data-secret-value] code").sole.text
      credential = ClientSecretCredential.where(issuance_id: issuance.id).sole

      assert credential.matches_secret?(raw)
      assert_nil credential.confirmed_at
      post(presentation_path, headers: document)

      assert_response :see_other
      assert_not_includes response.body, raw
      patch(issuance_path, params: { stored: "1" }, headers: document)

      assert_response :see_other
      complete_secret_screen_step_up(issuer, claims, issuance_path, scope: "settings_secret_credential")
      patch(issuance_path, params: { stored: "1" }, headers: document)

      assert_response :see_other
      assert_predicate credential.reload.confirmed_at, :present?
      path = base_app_secret_path(credential.public_id, ri: "jp")
      edit_path = edit_base_app_secret_path(credential.public_id, ri: "jp")
      get(path)

      assert_response :ok
      assert_equal URI(path).path, URI(inertia_props.fetch("action")).path
      original_name = credential.name
      rename_session = cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      unverified_session = seed_rp_cell_session(
        cell: entry.cell, issuer:, subject: actor.public_id,
        sid: PublicId.generate, absolute_expires_at: 1.hour.from_now,
      )
      unverified_session.update!(visa_status_valid_until: 5.minutes.from_now)
      cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = unverified_session.public_id
      assert_no_difference "ClientSecretAuditOutbox.count" do
        patch(path, params: { name: "Renamed" }, headers: document)

        assert_response :see_other
        query = URI.decode_www_form(URI(response.location).query).to_h

        assert_equal BaseAppSecretManagement::SCOPE, query.fetch("scope")
        assert_equal original_name, credential.reload.name
      end
      cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = rename_session

      post(
        base_app_verification_path(ri: "jp"),
        params: { scope: "settings_secret_view", return_target: URI(edit_path).path },
      )

      assert_response :see_other
      assert_equal URI(edit_path).path, URI(response.location).path
      assert_no_difference "ClientSecretAuditOutbox.count" do
        patch(path, params: { name: "Renamed" }, headers: document)

        assert_response :see_other
        assert_equal "/verification", URI(response.location).path
        assert_equal original_name, credential.reload.name
      end
      stale_verification = response.location
      delete(path, headers: document)

      assert_response :see_other
      get(stale_verification)

      assert_response :bad_request
      assert_nil credential.reload.revoked_at
      patch(path, params: { name: "Renamed" }, headers: document)

      assert_response :see_other
      complete_secret_screen_step_up(issuer, claims, edit_path, scope: BaseAppSecretManagement::SCOPE)
      assert_no_difference "ClientSecretAuditOutbox.count" do
        patch(path, params: { name: "" }, headers: document)

        assert_response :unprocessable_content
        assert_equal original_name, credential.reload.name
      end
      assert_difference "ClientSecretAuditOutbox.where(event_name: 'secret.renamed').count", 1 do
        patch(path, params: { name: "Renamed" }, headers: document)

        assert_response :see_other
        assert_equal "Renamed", credential.reload.name
      end
      delete(path, headers: document)

      assert_response :see_other
      assert_nil credential.reload.revoked_at
      complete_secret_screen_step_up(issuer, claims, edit_path, scope: "settings_secret_credential")
      delete(path, headers: document)

      assert_response :see_other
      assert_predicate credential.reload.revoked_at, :present?
      assert_equal 5, ClientSecretManagementReceipt.where(client: actor).count
    end
  ensure
    clean_secret_screen_actor(actor) if actor
    if unverified_session
      unverified_binding = unverified_session.op_session_binding
      RpBaseAppSessionAuthenticationEvidence.find_by!(rp_session: unverified_session).delete
      unverified_session.delete
      unverified_binding.delete
    end
    clean_secret_screen_rp_session(original) if original
  end

  # rubocop:enable Minitest/MultipleAssertions

  test "App Secret reservation rejects full capacity and limits the sixth create request" do
    entry, issuer, original, claims, = prepare_http_flow("app")
    actor = Client.find_by!(public_id: claims.fetch(:sub))
    seed_full_secret_capacity(actor)
    document = { "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document" }
    new_path = new_base_app_secret_path(ri: "jp")
    create_path = base_app_secrets_path(ri: "jp")

    as_rp_cell(entry.cell.client_id) do
      complete_secret_screen_step_up(issuer, claims, new_path)
      get(new_path)

      assert_response :ok
      input = { operation_id: inertia_props.fetch("operation_id") }
      post(create_path, params: input, headers: document)

      assert_response :see_other
      complete_secret_screen_step_up(issuer, claims, new_path, scope: "settings_secret_credential")
      assert_no_difference ["ClientSecretIssuance.count", "ClientSecretManagementReceipt.count"] do
        4.times do
          post(create_path, params: input, headers: document)

          assert_response :conflict
        end
        post(create_path, params: input, headers: document)

        assert_response :too_many_requests
        assert_equal "60", response.headers.fetch("Retry-After")
      end
    end
  ensure
    clean_secret_screen_actor(actor) if actor
    clean_secret_screen_rp_session(original) if original
  end

  test "rotation only carries an existing Secret issuance bound to the verified target" do
    issuance = PublicId.generate
    result = exchange_step_up(realm: "app", return_target: "/secret_issuances/#{issuance}")
    replacement, original = result.values_at(:session, :original_session)

    assert_not_equal original.public_id, replacement.public_id
    assert replacement.continues_secret_issuance?(issuance_ref: issuance, browser_session_ref: original.public_id)
    assert_not replacement.continues_secret_issuance?(
      issuance_ref: PublicId.generate, browser_session_ref: original.public_id,
    )
    assert_not replacement.continues_secret_issuance?(
      issuance_ref: issuance, browser_session_ref: PublicId.generate,
    )
  end

  { "app" => RpBaseAppSessionStepUpEvidence, "org" => RpBaseOrgSessionStepUpEvidence }.each do |realm, evidence_model|
    test "#{realm} callback verifies and installs Visa step-up evidence once" do
      result = exchange_step_up(realm:)
      rp_session, claims = result.values_at(:session, :claims)
      evidence = evidence_model.find_by!(rp_session:)

      assert_equal "/identity", result.fetch(:target)
      assert_equal claims.fetch(:acr), evidence.acr
      assert_equal claims.fetch(:auth_time), evidence.auth_time
      assert_equal Digest::SHA256.hexdigest(claims.fetch(:jti)), evidence.id_token_jti_digest
      original = result.fetch(:original_session)
      if realm == "app"
        assert_predicate original.reload.revoked_at, :present?
        assert_not_equal original.public_id, rp_session.public_id
        assert_equal original.op_session_binding_id, rp_session.op_session_binding_id
        assert_equal claims.fetch(:auth_time), RpBaseAppSessionAuthenticationEvidence.find_by!(rp_session:).auth_time
      else
        assert_equal result.fetch(:session_attributes), rp_session.reload.attributes
      end
    end

    test "#{realm} installed evidence is usable only within the five-minute window" do
      result = exchange_step_up(realm:)
      entry = RpStepUpCellRegistry.fetch(RpCellBinding.fetch("rp_base_#{realm}"))
      auth_time = result.fetch(:claims).fetch(:auth_time)
      actor, access_state, session = result.values_at(:actor, :access_state, :session)

      { -1 => false, 0 => true, 299 => true, 300 => false, 301 => false }.each do |age, accepted|
        entry.record_class.stub(:database_now, Time.zone.at(auth_time + age)) do
          evidence = StepUpEvidenceResolver.call(access_state:, actor:, cell: entry.cell)

          assert_equal accepted, evidence.present?, "resolver at age #{age}"
          verified = StepUpEvidenceVerifier.call(evidence:, actor:, token: session)

          assert_equal accepted, verified, "verifier at age #{age}"
        end
      end
    end

    test "#{realm} installed step-up evidence cannot authorize an actor in the other realm" do
      cell = RpCellBinding.fetch("rp_base_#{realm}")
      other_realm = (realm == "app") ? "org" : "app"
      other_cell = RpCellBinding.fetch("rp_base_#{other_realm}")
      original = exchange_step_up(realm:)
      other = exchange_step_up(realm: other_realm)
      evidence = StepUpEvidenceResolver.call(access_state: original[:access_state], actor: original[:actor], cell:)

      assert_predicate evidence, :present?
      assert_nil StepUpEvidenceResolver.call(
        access_state: original[:access_state], actor: other[:actor], cell: other_cell,
      )
      assert_not StepUpEvidenceVerifier.call(evidence:, actor: other[:actor], token: other[:session])
    end

    %i(sign_out backchannel_logout session_revocation).each do |revocation|
      test "#{realm} installed step-up evidence is refused after #{revocation}" do
        cell = RpCellBinding.fetch("rp_base_#{realm}")
        result = exchange_step_up(realm:)
        actor, access_state, session = result.values_at(:actor, :access_state, :session)
        evidence = StepUpEvidenceResolver.call(access_state:, actor:, cell:)

        assert StepUpEvidenceVerifier.call(evidence:, actor:, token: session)
        revoke_step_up_session(revocation, cell, session, result.fetch(:claims))

        assert_nil StepUpEvidenceResolver.call(access_state:, actor:, cell:)
        assert_not StepUpEvidenceVerifier.call(evidence:, actor:, token: session)
      end
    end

    test "#{realm} birthdate and passkey detail reuse the same step-up evidence" do
      entry = RpStepUpCellRegistry.fetch(RpCellBinding.fetch("rp_base_#{realm}"))
      issuer = rp_test_issuer_for(OidcClientRegistry.find!(entry.cell.client_id))
      result = exchange_step_up(realm:, issuer:)
      actor, rp_session = result.values_at(:actor, :session)
      paths = protected_identity_paths(actor, realm)
      auth_time = result.fetch(:claims).fetch(:auth_time)
      rp_session.update!(visa_status_valid_until: Time.zone.at(auth_time + 600))
      configure_browser_session(realm, rp_session)

      as_rp_cell(entry.cell.client_id) do
        stub_outbound_http(Faraday::Adapter::Test::Stubs.new) do
          assert_protected_identity_window(entry, paths, auth_time)
        end
      end

      assert_equal 1, evidence_model.where(rp_session:).count
    end

    test "#{realm} avatar transfer request checks installed step-up evidence before input validation" do
      cell = RpCellBinding.fetch("rp_base_#{realm}")
      issuer = rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id))
      result = exchange_step_up(realm:, issuer:)
      actor, access_state, session = result.values_at(:actor, :access_state, :session)
      evidence = StepUpEvidenceResolver.call(access_state:, actor:, cell:)
      arguments = {
        actor:,
        surface: realm,
        subject_public_id: actor.public_id,
        avatar_public_id: PublicId.generate,
        target_surface: (realm == "app") ? "org" : "app",
        target_collective_public_id: PublicId.generate,
        idempotency_key: "invalid",
        request_fingerprint: "invalid",
        step_up_token: session,
      }
      old = evidence.with(auth_time: evidence.auth_time - 301)
      foreign = evidence.with(sid: PublicId.generate)

      [nil, old, foreign].each do |invalid|
        error =
          assert_raises(AvatarOwnershipTransfers::InvalidTransfer) do
            AvatarOwnershipTransfers::RegistryRequestOperation.call(**arguments, step_up_evidence: invalid)
          end

        assert_equal "Avatar transfer Step-Up evidence is unavailable", error.message
      end

      error =
        assert_raises(AvatarOwnershipTransfers::InvalidTransfer) do
          AvatarOwnershipTransfers::RegistryRequestOperation.call(**arguments, step_up_evidence: evidence)
        end

      assert_equal "idempotency key must be canonical UUID v4 or v7", error.message
    end

    test "#{realm} avatar transfer reserves only if the installed proof survives the transactional recheck" do
      cell = RpCellBinding.fetch("rp_base_#{realm}")
      result = exchange_step_up(realm:)
      actor, access_state, session = result.values_at(:actor, :access_state, :session)
      evidence = StepUpEvidenceResolver.call(access_state:, actor:, cell:)
      arguments = avatar_transfer_arguments(realm, actor, session, evidence)
      record = RpStepUpCellRegistry.fetch(cell).record_class
      live_time = Time.zone.at(evidence.auth_time + 299)
      clock_reads = [live_time, live_time + 1.second]

      record.stub(:database_now, -> { clock_reads.shift || (live_time + 1.second) }) do
        assert_no_difference "AvatarTransferReservation.count" do
          error =
            assert_raises(AvatarOwnershipTransfers::InvalidTransfer) do
              AvatarOwnershipTransfers::RegistryRequestOperation.call(**arguments)
            end

          assert_equal "Avatar transfer Step-Up evidence is unavailable", error.message
        end
      end

      assert_empty clock_reads
      assert_difference "AvatarTransferReservation.count", 1 do
        reservation = AvatarOwnershipTransfers::RegistryRequestOperation.call(**arguments)

        assert_equal "pending", reservation.reload.state
      end
    end

    test "#{realm} callback refuses a signed token with an unrelated authentication class" do
      result = exchange_step_up(realm:, claim_overrides: { acr: "urn:example:other" })

      assert_nil result.fetch(:target)
      assert_not evidence_model.exists?(rp_session: result.fetch(:session))
      assert_signed_token_refusal_audit(realm, result.fetch(:session))
    end

    test "#{realm} callback refuses a signed token for a different OP session" do
      result = exchange_step_up(realm:, claim_overrides: { sid: PublicId.generate })

      assert_nil result.fetch(:target)
      assert_not evidence_model.exists?(rp_session: result.fetch(:session))
      assert_signed_token_refusal_audit(realm, result.fetch(:session))
    end

    test "#{realm} callback refuses a signed token for a different subject" do
      other_subject = (realm == "app") ? PublicId.generate : SecureRandom.hex(8).upcase
      result = exchange_step_up(realm:, claim_overrides: { sub: other_subject })

      assert_nil result.fetch(:target)
      assert_not evidence_model.exists?(rp_session: result.fetch(:session))
      assert_signed_token_refusal_audit(realm, result.fetch(:session))
    end

    {
      "a future authentication time" => -> { { auth_time: 60.seconds.from_now.to_i } },
      "a stale authentication time" => -> { { auth_time: 301.seconds.ago.to_i } },
      "an unrelated nonce" => -> { { nonce: SecureRandom.urlsafe_base64(32) } },
    }.each do |description, claim_overrides|
      test "#{realm} callback refuses a signed token with #{description}" do
        result = exchange_step_up(realm:, claim_overrides: claim_overrides.call)
        entry = RpStepUpCellRegistry.fetch(RpCellBinding.fetch("rp_base_#{realm}"))
        session = result.fetch(:session)
        state = entry.state_class.find_by!(rp_session: session)
        outbox = (realm == "app") ? RpStepUpAuditOutbox : RpBaseOrgStepUpAuditOutbox

        assert_nil result.fetch(:target)
        assert_not evidence_model.exists?(rp_session: session)
        assert_equal entry.status_class::REFUSED, state.state_id
        refusal = outbox.where(context_ref: state.public_id, event_type: "step_up.refused").sole

        assert_equal "op_error", refusal.reason_code
      end
    end

    required_claims = %i(iss sub aud exp iat auth_time nonce jti sid acr amr nbf typ act)
    required_claims << :authentication_epoch if realm == "app"
    required_claims.each do |claim|
      test "#{realm} callback refuses a signed token without #{claim}" do
        result = exchange_step_up(realm:, omit_claim: claim)

        assert_nil result.fetch(:target)
        assert_not evidence_model.exists?(rp_session: result.fetch(:session))
        assert_signed_token_refusal_audit(realm, result.fetch(:session))
      end
    end

    test "#{realm} callback refuses TOTP in Advanced Security Mode" do
      result = exchange_step_up(realm:, advanced: true, claim_overrides: { amr: ["totp"] })
      rp_session = result.fetch(:session)
      entry = RpStepUpCellRegistry.fetch(RpCellBinding.fetch("rp_base_#{realm}"))

      assert_nil result.fetch(:target)
      assert_not evidence_model.exists?(rp_session:)
      assert_equal entry.status_class::REFUSED, entry.state_class.find_by!(rp_session:).state_id
    end

    test "#{realm} callback returns to the initiating page after Visa cancellation" do
      result = exchange_step_up(realm:, cancel: true)
      rp_session = result.fetch(:session)
      entry = RpStepUpCellRegistry.fetch(RpCellBinding.fetch("rp_base_#{realm}"))

      assert_equal "/identity", result.fetch(:target)
      assert_not evidence_model.exists?(rp_session:)
      assert_equal result.fetch(:session_attributes), rp_session.reload.attributes
      assert_equal entry.status_class::CANCELLED, entry.state_class.find_by!(rp_session:).state_id
    end

    test "#{realm} HTTP callback installs evidence and redirects only once" do
      entry, issuer, rp_session, claims, return_target = prepare_http_flow(realm)
      refresh_model = (realm == "app") ? RpBaseAppSessionRefreshToken : RpBaseOrgSessionRefreshToken
      refresh = refresh_model.create!(
        rp_session:, refresh_token: "existing-rp-refresh-fixture", refresh_expires_at: 1.hour.from_now,
      )
      refresh_attributes = refresh.attributes
      session_attributes = rp_session.attributes
      sign_in_attributes = session_sign_in_attributes(rp_session)
      fields = {}
      stubs = visa_http_stubs(issuer, claims, fields, cancel: false, timeout: false)

      as_rp_cell(entry.cell.client_id) do
        stub_outbound_http(stubs) do
          assert_http_start(fields, return_target)
          params = { ri: "jp", code: "c" * 43, iss: issuer, state: fields.fetch("state") }

          other_session = assert_foreign_session_callback_refused(entry, issuer, claims, params)
          configure_browser_session(realm, rp_session)
          get("/verification/oidc/callback", params:)

          assert_response :see_other
          assert_equal return_target, URI(response.location).path
          get("/verification/oidc/callback", params:)

          assert_response :conflict
          assert_nil response.location

          if realm == "app"
            assert_replaced_app_session(entry, rp_session, refresh, claims)
            assert_stale_app_cookie_refused(rp_session, return_target)
            get(return_target, params: { ri: "jp" })

            assert_response :ok
            assert_select 'meta[name="base-app-session-change"][content="rotated"]'
          end

          configure_browser_session(realm, other_session)
          get(return_target, params: { ri: "jp" })

          assert_response :unauthorized
          assert_not evidence_model.exists?(rp_session: other_session)
        end
      end
      stubs.verify_stubbed_calls

      if realm == "app"
        replacement = entry.session_class.find_by!(
          op_session_binding_id: rp_session.op_session_binding_id, revoked_at: nil,
        )
        new_refresh = refresh_model.find_by!(rp_session: replacement)

        assert_refresh_after_step_up(entry, replacement, issuer, new_refresh)
        next
      end

      state = entry.state_class.find_by!(rp_session:)
      replay = RpBaseOrgStepUpAuditOutbox.where(
        context_ref: state.public_id, event_type: "step_up.attempt_rejected",
      ).sole

      assert_equal "duplicate_callback", replay.reason_code
      assert_equal claims.fetch(:auth_time), evidence_model.where(rp_session:).sole.auth_time
      assert_equal session_attributes, rp_session.reload.attributes
      assert_equal sign_in_attributes, session_sign_in_attributes(rp_session)
      assert_equal refresh_attributes, refresh.reload.attributes
      assert_equal 1, refresh_model.where(rp_session:).count
      assert_refresh_after_step_up(entry, rp_session, issuer, refresh)
    end

    test "#{realm} HTTP cancellation redirects to the stored page once without authorizing it" do
      entry, issuer, rp_session, claims, return_target = prepare_http_flow(realm)
      fields = {}
      stubs = visa_http_stubs(issuer, claims, fields, cancel: true, timeout: false)

      as_rp_cell(entry.cell.client_id) do
        stub_outbound_http(stubs) do
          scope = "settings_birthdate" if realm == "app"

          assert_cancellation_callback(issuer, fields, return_target, scope:)
        end
      end
      stubs.verify_stubbed_calls

      assert_not evidence_model.exists?(rp_session:)
      assert_equal entry.status_class::CANCELLED, entry.state_class.find_by!(rp_session:).state_id
      outbox = (realm == "app") ? RpStepUpAuditOutbox : RpBaseOrgStepUpAuditOutbox
      rejection = outbox.where(subject_ref: claims.fetch(:sub), event_type: "step_up.attempt_rejected")
        .find_by!(reason_code: "state_mismatch")

      assert_not_equal rp_session.public_id, rejection.context_ref
      assert_equal rejection.context_ref, rejection.payload.fetch("context_ref")
    end

    test "#{realm} HTTP login_required explains how to retry after recording one refusal" do
      entry, issuer, rp_session, claims, return_target = prepare_http_flow(realm)
      fields = {}
      stubs = visa_http_stubs(issuer, claims, fields, cancel: true, timeout: false)

      as_rp_cell(entry.cell.client_id) do
        stub_outbound_http(stubs) do
          assert_http_start(fields, return_target)
          callback = "/verification/oidc/callback"
          params = { ri: "jp", error: "login_required", iss: issuer, state: fields.fetch("state") }

          get callback, params: params.merge(state: SecureRandom.urlsafe_base64(32))

          assert_response :conflict
          assert_not_includes response.body, "target_link_uri"

          get callback, params: params.merge(iss: "https://issuer.example.invalid")

          assert_response :conflict
          assert_not_includes response.body, "target_link_uri"

          get(callback, params:)

          assert_response :unauthorized
          assert_includes response.headers.fetch("Cache-Control"), "no-store"
          assert_equal rp_session.public_id, cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
          assert_select "h1", text: I18n.t("auth.step_up.login_required.title")
          sign_in = public_send(
            (realm == "app") ? :base_app_sign_show_path : :base_org_sign_show_path,
            ri: "jp", target_link_uri: return_target,
          )

          assert_select "a[href=?]", sign_in
          assert_not_includes sign_in, "state="

          get(callback, params:)

          assert_response :conflict
          assert_not_includes response.body, "target_link_uri"
        end
      end
      stubs.verify_stubbed_calls

      assert_not evidence_model.exists?(rp_session:)
      pending = entry.state_class.find_by!(rp_session:)

      assert_equal entry.status_class::REFUSED, pending.state_id

      outbox = (realm == "app") ? RpStepUpAuditOutbox : RpBaseOrgStepUpAuditOutbox
      refusals = outbox.where(context_ref: pending.public_id, event_type: "step_up.refused", reason_code: "op_error")

      assert_equal 1, refusals.count
    end

    test "#{realm} HTTP callback refuses the initiating session in a different browser" do
      entry, issuer, rp_session, claims, return_target = prepare_http_flow(realm)
      fields = {}
      stubs = visa_http_stubs(issuer, claims, fields, cancel: true, timeout: false)

      as_rp_cell(entry.cell.client_id) do
        stub_outbound_http(stubs) do
          assert_http_start(fields, return_target)
          pending = entry.state_class.find_by!(rp_session:)
          params = { ri: "jp", iss: issuer, state: fields.fetch("state"), code: "c" * 43 }
          other_browser = open_session
          other_browser.host!(request.host)
          other_browser.https!
          other_browser.cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = rp_session.public_id

          other_browser.post("/verification", params: { ri: "jp", return_target: })

          assert_equal 303, other_browser.response.status
          other_pending = entry.state_class.find_by!(state_digest: Digest::SHA256.hexdigest(fields.fetch("state")))

          assert_not_equal pending.browser_binding_digest, other_pending.browser_binding_digest
          other_browser.get("/verification/oidc/callback", params:)

          assert_equal 409, other_browser.response.status
          assert_nil other_browser.response.location
          assert_equal entry.status_class::PENDING, pending.reload.state_id
          assert_not evidence_model.exists?(rp_session:)
          other_browser.get("/verification/oidc/callback", params:)

          assert_equal 409, other_browser.response.status
          outbox = (realm == "app") ? RpStepUpAuditOutbox : RpBaseOrgStepUpAuditOutbox
          rejection = outbox.where(context_ref: pending.public_id, event_type: "step_up.attempt_rejected").sole

          assert_equal "foreign_browser", rejection.reason_code

          get("/verification/oidc/callback", params: params.except(:code).merge(error: "access_denied"))

          assert_response :see_other
          assert_equal entry.status_class::CANCELLED, pending.reload.state_id
        end
      end
      stubs.verify_stubbed_calls
    end

    test "#{realm} HTTP callback rejects malformed results before token exchange" do
      entry, issuer, rp_session, claims, return_target = prepare_http_flow(realm)
      fields = {}
      stubs = visa_http_stubs(issuer, claims, fields, cancel: true, timeout: false)

      as_rp_cell(entry.cell.client_id) do
        stub_outbound_http(stubs) do
          assert_http_start(fields, return_target)
          params = { ri: "jp", iss: issuer, state: fields.fetch("state") }
          state = entry.state_class.find_by!(rp_session:)

          [
            params.merge(iss: "https://unexpected-issuer.example.test", code: "c" * 43),
            params,
            params.merge(code: "c" * 43, error: "server_error"),
          ].each do |invalid|
            get("/verification/oidc/callback", params: invalid)

            assert_response :conflict
            assert_equal entry.status_class::PENDING, state.reload.state_id
            assert_nil response.location
          end

          get("/verification/oidc/callback", params: params.merge(error: "server_error"))

          assert_response :conflict
          assert_equal entry.status_class::REFUSED, state.reload.state_id
          outbox = (realm == "app") ? RpStepUpAuditOutbox : RpBaseOrgStepUpAuditOutbox
          refusal = outbox.where(context_ref: state.public_id, event_type: "step_up.refused").sole
          rejection = outbox.where(context_ref: state.public_id, event_type: "step_up.attempt_rejected").sole

          assert_equal "state_mismatch", rejection.reason_code
          assert_equal "op_error", refusal.reason_code
          assert_not evidence_model.exists?(rp_session:)
        end
      end
      stubs.verify_stubbed_calls
    end

    %w(invalid_grant invalid_request).each do |op_error|
      test "#{realm} HTTP callback records Visa redemption rejection #{op_error} as a refusal" do
        entry, issuer, rp_session, claims, return_target = prepare_http_flow(realm)
        fields = {}
        stubs = visa_http_stubs(issuer, claims, fields, cancel: true, timeout: false)
        stubs.post("#{issuer}/oauth/token") { [400, {}, JSON.generate(error: op_error)] }

        as_rp_cell(entry.cell.client_id) do
          stub_outbound_http(stubs) do
            assert_http_start(fields, return_target)
            params = { ri: "jp", iss: issuer, state: fields.fetch("state"), code: "c" * 43 }
            get("/verification/oidc/callback", params:)

            assert_response :conflict
          end
        end
        stubs.verify_stubbed_calls
        state = entry.state_class.find_by!(rp_session:)
        outbox = (realm == "app") ? RpStepUpAuditOutbox : RpBaseOrgStepUpAuditOutbox
        result = outbox.where(context_ref: state.public_id, event_type: %w(step_up.refused step_up.indeterminate)).sole

        assert_equal entry.status_class::REFUSED, state.state_id
        assert_equal "op_error", result.reason_code
        assert_not evidence_model.exists?(rp_session:)
      end
    end

    test "#{realm} callback expires pending state at fifteen minutes" do
      result = exchange_step_up(realm:, cancel: true, expire_pending: true)
      rp_session = result.fetch(:session)
      entry = RpStepUpCellRegistry.fetch(RpCellBinding.fetch("rp_base_#{realm}"))

      assert_nil result.fetch(:target)
      assert_not evidence_model.exists?(rp_session:)
      state = entry.state_class.find_by!(rp_session:)
      outbox = (realm == "app") ? RpStepUpAuditOutbox : RpBaseOrgStepUpAuditOutbox
      expired = outbox.where(context_ref: state.public_id, event_type: "step_up.expired").sole

      assert_equal entry.status_class::EXPIRED, state.state_id
      assert_equal "expired", expired.reason_code
    end

    test "#{realm} callback records an indeterminate code exchange on Visa timeout" do
      result = exchange_step_up(realm:, timeout: true)
      rp_session = result.fetch(:session)
      entry = RpStepUpCellRegistry.fetch(RpCellBinding.fetch("rp_base_#{realm}"))

      assert_not evidence_model.exists?(rp_session:)
      assert_equal result.fetch(:session_attributes), rp_session.reload.attributes
      assert_equal entry.status_class::INDETERMINATE, entry.state_class.find_by!(rp_session:).state_id
    end

    %i(sign_out backchannel_logout).each do |logout|
      test "#{realm} callback cannot install evidence after #{logout} during token exchange" do
        result = exchange_step_up(realm:, logout:)
        rp_session = result.fetch(:session)
        entry = RpStepUpCellRegistry.fetch(RpCellBinding.fetch("rp_base_#{realm}"))

        assert_nil result.fetch(:target)
        assert_predicate rp_session.reload.revoked_at, :present?
        assert_not evidence_model.exists?(rp_session:)
        assert_equal entry.status_class::REFUSED, entry.state_class.find_by!(rp_session:).state_id
      end
    end
  end

  test "Org IAM grants and revokes a capability from the browser after step-up" do
    ChronicleRetentionPolicy.find_or_create_by!(code: "compliance") do |policy|
      policy.name = "Compliance"
      policy.duration_days = 365
      policy.permanent = false
    end
    cell = RpCellBinding.fetch("rp_base_org")
    issuer = rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id))
    actor, session = exchange_step_up(realm: "org", issuer:).values_at(:actor, :session)
    OperatorPasskeyTestSupport.give_two_active_passkeys!(actor)
    session.update!(visa_status_valid_until: 5.minutes.from_now)
    capabilities = [
      OperatorCapabilityGrant::IAM_CAPABILITY_READ, OperatorCapabilityGrant::IAM_CAPABILITY_GRANT,
      OperatorCapabilityGrant::IAM_CAPABILITY_REVOKE, OperatorCapabilityGrant::TECH_ACCESS,
    ]
    capabilities.each do |capability|
      OperatorCapabilityGrant.create!(
        operator: actor, origin: "bootstrap", capability:, reason_code: "bootstrap",
        starts_at: 1.minute.ago, expires_at: 1.day.from_now,
      )
    end
    target = create_actor("org", advanced: true)
    configure_browser_session("org", session)
    as_rp_cell(cell.client_id) do
      stub_outbound_http(Faraday::Adapter::Test::Stubs.new) do
        get new_base_org_iam_grant_path(ri: "jp")

        assert_response :ok
        post base_org_iam_grants_path(ri: "jp"), params: {
          operator_public_id: target.public_id,
          capability: OperatorCapabilityGrant::TECH_ACCESS,
          reason_code: "duty_assignment",
          duration_days: "30",
          operation_id: SecureRandom.uuid,
        }

        assert_response :see_other
        grant = OperatorCapabilityGrant.find_by!(operator: target, capability: OperatorCapabilityGrant::TECH_ACCESS)
        follow_redirect!

        assert_response :ok
        get new_base_org_iam_grant_revocation_path(grant.public_id, ri: "jp")

        assert_response :ok
        post base_org_iam_grant_revocation_path(grant.public_id, ri: "jp"),
             params: { reason_code: "duty_ended", operation_id: SecureRandom.uuid }

        assert_response :see_other
        assert_predicate grant.reload, :revoked?
      end
    end
  end

  test "Org support revokes a client's local sessions from the browser after step-up" do
    ChronicleRetentionPolicy.find_or_create_by!(code: "compliance") do |policy|
      policy.name = "Compliance"
      policy.duration_days = 365
      policy.permanent = false
    end
    cell = RpCellBinding.fetch("rp_base_org")
    issuer = rp_test_issuer_for(OidcClientRegistry.find!(cell.client_id))
    actor, session = exchange_step_up(realm: "org", issuer:).values_at(:actor, :session)
    OperatorPasskeyTestSupport.give_two_active_passkeys!(actor)
    session.update!(visa_status_valid_until: 5.minutes.from_now)
    [OperatorCapabilityGrant::SUPPORT_ACCOUNT_READ_APP,
     OperatorCapabilityGrant::SUPPORT_SESSION_REVOKE_APP,].each do |capability|
      OperatorCapabilityGrant.create!(
        operator: actor, origin: "bootstrap", capability:, reason_code: "bootstrap",
        starts_at: 1.minute.ago, expires_at: 1.day.from_now,
      )
    end
    target = create_actor("app", advanced: false)
    app_cell = RpCellBinding.fetch("rp_base_app")
    app_issuer = rp_test_issuer_for(OidcClientRegistry.find!(app_cell.client_id))
    target_session = seed_rp_cell_session(
      cell: app_cell, issuer: app_issuer, subject: target.public_id,
      sid: PublicId.generate, absolute_expires_at: 1.hour.from_now,
    )
    configure_browser_session("org", session)
    operation_id = SecureRandom.uuid
    as_rp_cell(cell.client_id) do
      stub_outbound_http(Faraday::Adapter::Test::Stubs.new) do
        get new_base_org_support_client_revocation_path(target.public_id, ri: "jp")

        assert_response :ok
        post base_org_support_client_revocations_path(target.public_id, ri: "jp"),
             params: { reason_code: "security_incident", operation_id: }

        assert_response :see_other
        follow_redirect!

        assert_response :ok
      end
    end

    assert_predicate target_session.reload.revoked_at, :present?
    assert_nil target_session.op_session_binding.reload.revoked_at
    assert_equal 1, Chronicle.find_by!(event_uuid: operation_id).changeset.fetch("revoked_count")
  end

  test "app callback refuses a signed token for a different authentication epoch" do
    result = exchange_step_up(realm: "app", claim_overrides: { authentication_epoch: 42 })

    assert_nil result.fetch(:target)
    assert_not RpBaseAppSessionStepUpEvidence.exists?(rp_session: result.fetch(:session))
  end

  %w(passkey totp).each do |method|
    test "app Secret sign-in can step up with #{method}" do
      entry, issuer, session, claims, return_target = prepare_http_flow("app")
      sign_in = RpBaseAppSessionAuthenticationEvidence.find_by!(rp_session: session)
      sign_in.update!(acr: "aal1", amr: ["secret"])
      fields = {}
      stubs = visa_http_stubs(issuer, claims.merge(amr: [method]), fields, cancel: false, timeout: false)

      as_rp_cell(entry.cell.client_id) do
        stub_outbound_http(stubs) do
          get(return_target, params: { ri: "jp" })

          assert_response :unauthorized

          assert_http_start(fields, return_target)
          get(
            "/verification/oidc/callback",
            params: { ri: "jp", code: "c" * 43, iss: issuer, state: fields.fetch("state") },
          )

          assert_response :see_other
          replacement = RpBaseAppSession.find_by!(public_id: cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE])

          assert_predicate session.reload.revoked_at, :present?
          assert_equal [method], RpBaseAppSessionStepUpEvidence.find_by!(rp_session: replacement).amr
        end
      end
      stubs.verify_stubbed_calls
    end
  end

  test "org Standby authentication cannot start Base FAPI step-up" do
    entry, issuer, session, claims, return_target = prepare_http_flow("org")
    actor = Operator.find_by!(public_id: claims.fetch(:sub))
    sign_in = RpBaseOrgSessionAuthenticationEvidence.find_by!(rp_session: session)
    context = AuthenticationContextValue::STANDBY_KEY
    sign_in.authentication_context = context

    assert_not sign_in.valid?
    assert_includes sign_in.errors.attribute_names, :authentication_context

    access = build_access_state(entry, session, issuer:, subject: claims.fetch(:sub), sid: claims.fetch(:sid))
    standby = access.with(payload: access.payload.merge(AuthenticationContextValue::CLAIM => context))

    stub_outbound_http(Faraday::Adapter::Test::Stubs.new) do
      assert_no_difference(
        [-> { entry.state_class.where(rp_session: session).count },
         -> { RpBaseOrgSessionStepUpEvidence.where(rp_session: session).count },],
      ) do
        refusal =
          assert_raises(RpStepUpStartIssuer::Refused) do
            RpStepUpStartIssuer.call(
              cell: entry.cell, access_state: standby, actor:, browser_binding: SecureRandom.urlsafe_base64(32),
              return_target:,
            )
          end

        assert_equal "authentication_context_invalid", refusal.reason_code
      end
    end
  end

  private

  def assert_foreign_session_callback_refused(entry, issuer, claims, params)
    other_session = seed_rp_cell_session(
      cell: entry.cell, issuer:, subject: claims.fetch(:sub), sid: PublicId.generate,
      absolute_expires_at: 1.hour.from_now,
    )
    other_session.update!(visa_status_valid_until: 5.minutes.from_now)
    cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = other_session.public_id
    get("/verification/oidc/callback", params:)

    assert_response :conflict
    assert_nil response.location
    other_session
  end

  def session_sign_in_attributes(session)
    loaded = session.class.includes(:authentication_evidence).find(session.id)
    loaded.authentication_evidence.attributes
  end

  def assert_replaced_app_session(entry, old_session, old_refresh, claims)
    cookie = cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
    replacement = entry.session_class.find_by!(public_id: cookie)

    assert_not_equal old_session.public_id, cookie
    assert_predicate old_session.reload.revoked_at, :present?
    assert_not RpBaseAppSessionRefreshToken.exists?(old_refresh.id)
    assert_equal old_session.op_session_binding_id, replacement.op_session_binding_id
    assert_equal old_session.absolute_expires_at, replacement.absolute_expires_at
    assert_equal "new-rp-refresh-fixture", RpBaseAppSessionRefreshToken.find_by!(rp_session: replacement).refresh_token
    assert_equal claims.fetch(:auth_time), RpBaseAppSessionStepUpEvidence.find_by!(rp_session: replacement).auth_time
    assert_equal :superseded, BaseRpSessionAuthenticator.call(
      cell: entry.cell, local_session_id: old_session.public_id, issuer: claims.fetch(:iss),
    ).status
  end

  def assert_stale_app_cookie_refused(old_session, return_target)
    stale = open_session
    stale.host!(request.host)
    stale.https!
    stale.cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = old_session.public_id
    stale.get(return_target, params: { ri: "jp" })

    assert_equal 303, stale.response.status
    assert_equal "/sign", URI(stale.response.location).path
    assert_not_includes Array(stale.response.headers["Set-Cookie"]).join,
                        "#{OidcRpBrowserCredentialContract::SESSION_COOKIE}="
  end

  def assert_refresh_after_step_up(entry, session, issuer, refresh)
    origin = Oidc::AcmeServiceOrigin.from(issuer, default_scheme: "https")
    visa = BaseFapiVisaClient.new(origin:, realm: entry.cell.realm.to_sym)
    binding = entry.binding_class.find(session.op_session_binding_id)
    deadline = session.visa_status_valid_until
    token = refresh.refresh_token
    stubs =
      Faraday::Adapter::Test::Stubs.new do |stub|
        stub.post("/oauth/token") do |request|
          form = URI.decode_www_form(request.body).to_h

          assert_equal "refresh_token", form.fetch("grant_type")
          assert_equal token, form.fetch("refresh_token")
          json_response(token_type: "DPoP", access_token: "renewed-fixture-access", expires_in: 45)
        end
      end
    stub_outbound_http(stubs) do
      entry.record_class.stub(:database_now, deadline) do
        assert BaseRpSessionRefreshOperation.call(session:, binding:, visa:)
      end
    end
    stubs.verify_stubbed_calls

    assert_operator session.reload.visa_status_valid_until, :>, deadline
  end

  def assert_signed_token_refusal_audit(realm, session)
    entry = RpStepUpCellRegistry.fetch(RpCellBinding.fetch("rp_base_#{realm}"))
    state = entry.state_class.find_by!(rp_session: session)
    outbox = (realm == "app") ? RpStepUpAuditOutbox : RpBaseOrgStepUpAuditOutbox
    rejection = outbox.where(context_ref: state.public_id, event_type: "step_up.refused").sole

    assert_equal entry.status_class::REFUSED, state.state_id
    assert_equal "op_error", rejection.reason_code
  end

  def prepare_http_flow(realm)
    entry = RpStepUpCellRegistry.fetch(RpCellBinding.fetch("rp_base_#{realm}"))
    issuer = rp_test_issuer_for(OidcClientRegistry.find!(entry.cell.client_id))
    clear_visa_discovery_and_keys(issuer)
    actor = create_actor(realm, advanced: false)
    return_target = protected_identity_paths(actor, realm).first
    subject = actor.public_id
    sid = PublicId.generate
    rp_session = seed_rp_cell_session(
      cell: entry.cell, issuer:, subject:, sid:, absolute_expires_at: 1.hour.from_now,
    )
    rp_session.update!(visa_status_valid_until: 5.minutes.from_now)
    configure_browser_session(realm, rp_session)
    [entry, issuer, rp_session, visa_claims(entry, actor, issuer:, subject:, sid:), return_target]
  end

  def configure_browser_session(realm, rp_session)
    host!(ENV.fetch((realm == "app") ? "PUBLIC_BASE_SERVICE_URL" : "PUBLIC_BASE_STAFF_URL"))
    https!
    cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE] = rp_session.public_id
  end

  def seed_full_secret_capacity(actor)
    now = Client.database_now
    digest = Argon2::Password.create(SecureRandom.base58(32))
    ClientSecretCredential::MAX_PER_CLIENT.times do
      issuance = ClientSecretIssuance.create!(
        client: actor, origin_operation_id: SecureRandom.uuid, origin: "manual",
        attempt_number: 1, browser_session_ref: SecureRandom.alphanumeric(21), planned_count: 1,
        expires_at: now + 1.hour, presented_at: now, confirmed_at: now,
      )
      ClientSecretCredential.create!(
        client: actor, issuance:, name: "Capacity fixture", password_digest: digest, confirmed_at: now,
      )
    end
  end

  def clean_secret_screen_actor(actor)
    ClientSecretManagementReceipt.where(client: actor).delete_all
    ClientSecretAuditOutbox.where(client_ref: actor.public_id).delete_all
    ClientSecretCredential.where(client: actor).delete_all
    ClientSecretIssuance.where(client: actor).delete_all
    actor.client_emails.delete_all
    passkeys = ClientPasskey.where(user_id: actor.id)
    ClientPasskeyCredentialRecord.where(client_passkey_id: passkeys.select(:id)).delete_all
    passkeys.delete_all
    Client.where(id: actor.id).delete_all
  end

  def clean_secret_screen_rp_session(original)
    binding = original.op_session_binding
    identity = binding.identity_binding
    sessions = RpBaseAppSession.where(op_session_binding: binding)
    states = RpStepUpState.where(rp_session_id: sessions.select(:id))
    outbox = RpStepUpAuditOutbox.where(context_ref: states.select(:public_id))
    RpStepUpAuditOutboxAttempt.where(outbox_id: outbox.select(:id)).delete_all
    outbox.delete_all
    RpStepUpStateTransition.where(owner_id: states.select(:id)).delete_all
    RpBaseAppSessionStepUpEvidence.where(rp_session_id: sessions.select(:id)).delete_all
    RpSecretStepUpIntent.where(rp_step_up_state_id: states.select(:id)).delete_all
    states.delete_all
    RpBaseAppSessionAuthenticationEvidence.where(rp_session_id: sessions.select(:id)).delete_all
    RpBaseAppSessionRefreshToken.where(rp_session_id: sessions.select(:id)).delete_all
    sessions.delete_all
    binding.delete
    identity.delete
    RpBaseAppPrincipal.where(id: identity.principal_id).delete_all
  end

  def complete_secret_screen_step_up(issuer, claims, return_target, scope: nil)
    return_target = URI(return_target).path
    params = { ri: "jp", return_target:, scope: }
    if scope
      verification_url = response.location
      get(verification_url)

      assert_response :ok
      form = inertia_props.fetch("form")
      params = params.merge(pt: form.fetch("pt"))
    end
    clear_visa_discovery_and_keys(issuer)
    fields = {}
    stubs = visa_http_stubs(
      issuer, claims.merge(jti: SecureRandom.uuid), fields, cancel: false, timeout: false,
    )
    stub_outbound_http(stubs) do
      post("/verification", params:)

      assert_response :see_other
      get(
        "/verification/oidc/callback",
        params: { ri: "jp", code: "c" * 43, iss: issuer, state: fields.fetch("state") },
      )

      assert_response :see_other
      assert_equal return_target, URI(response.location).path
    end
    stubs.verify_stubbed_calls
  end

  def assert_http_start(fields, return_target)
    post("/verification", params: { ri: "jp", return_target: })

    assert_response :see_other
    assert_predicate URI.decode_www_form(URI(response.location).query).to_h.fetch("rt"), :present?
    assert_equal "login", fields.fetch("prompt")
    assert_equal StepUpEvidenceResolver::STEP_UP_ACR, JSON.parse(fields.fetch("claims")).dig("id_token", "acr", "value")
  end

  def assert_cancellation_callback(issuer, fields, return_target, scope:)
    assert_http_start(fields, return_target)
    callback = "/verification/oidc/callback"
    params = { ri: "jp", error: "access_denied", iss: issuer, state: fields.fetch("state") }
    get(callback, params: params.merge(state: SecureRandom.urlsafe_base64(32)))

    assert_response :conflict
    assert_nil response.location

    get(callback, params:)

    assert_response :see_other
    assert_equal return_target, URI(response.location).path

    get(callback, params:)

    assert_response :conflict
    assert_nil response.location

    navigation = { "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document" }
    get(return_target, params: { ri: "jp" }, headers: navigation)

    assert_response :see_other
    query = { return_target:, ri: "jp", scope: }.compact

    assert_redirected_to "/verification?#{URI.encode_www_form(query)}"
    assert_nil response.headers["WWW-Authenticate"]
  end

  def protected_identity_paths(actor, realm)
    reference =
      if realm == "app"
        ClientPasskey.create!(
          user: actor, webauthn_id: SecureRandom.uuid, external_id: SecureRandom.uuid,
          public_key: "step-up-passkey-detail-test", sign_count: 0, status_id: ClientPasskeyStatus::ACTIVE,
        ).public_id
      else
        OperatorPasskeyTestSupport.give_two_active_passkeys!(actor)
        actor.staff_passkeys.active.first!.external_id
      end
    ["/identity/birthdate", "/identity/passkeys/#{reference}"]
  end

  def assert_protected_identity_window(entry, paths, auth_time)
    { -1 => :see_other, 0 => :ok, 299 => :ok, 300 => :see_other, 301 => :see_other }.each do |age, status|
      entry.record_class.stub(:database_now, Time.zone.at(auth_time + age)) do
        paths.each do |path|
          get(path, params: { ri: "jp" }, headers: { "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document" })

          assert_response status, "#{entry.cell.realm} #{path} at age #{age}"
          assert_nil response.headers["WWW-Authenticate"]
        end
      end
    end
  end

  def exchange_step_up(realm:, logout: nil, advanced: false, cancel: false, timeout: false, expire_pending: false,
                       claim_overrides: {}, issuer: nil, omit_claim: nil, return_target: "/identity")
    cell = RpCellBinding.fetch("rp_base_#{realm}")
    entry = RpStepUpCellRegistry.fetch(cell)
    actor = create_actor(realm, advanced:)
    issuer ||= "https://visa-step-up-#{realm}-#{SecureRandom.hex(6)}.example.test"
    clear_visa_discovery_and_keys(issuer)
    subject = actor.public_id
    sid = PublicId.generate
    rp_session = seed_rp_cell_session(cell:, issuer:, subject:, sid:, absolute_expires_at: 1.hour.from_now)
    snapshot = rp_session.attributes
    access_state = build_access_state(entry, rp_session, issuer:, subject:, sid:)
    browser_nonce = SecureRandom.urlsafe_base64(32)
    claims = visa_claims(entry, actor, issuer:, subject:, sid:).merge(claim_overrides)
    fields = {}
    stubs =
      visa_http_stubs(issuer, claims, fields, cancel:, timeout:, omit_claim:) do
        case logout
        when :sign_out

          assert rp_session.revoke_for_sign_out!
        when :backchannel_logout
          apply_backchannel_logout(entry.cell, issuer, sid)
        end
      end

    target =
      stub_outbound_http(stubs) do
        RpStepUpStartIssuer.call(
          cell:, access_state:, actor:, browser_binding: browser_nonce, return_target: return_target,
        )
        callback = { cell:, rp_session:, state: fields.fetch("state"), issuer:, browser_nonce:, actor: }
        callback.merge!(cancel ? { code: nil, error: "access_denied" } : { code: "c" * 43, error: nil })
        return_target =
          if timeout
            assert_raises(AccessOpDataUnavailableError) { RpStepUpCallback.call(**callback) }
            nil
          elsif expire_pending
            pending = entry.state_class.find_by!(rp_session:)

            assert_in_delta 15.minutes, pending.expires_at - pending.created_at, 1
            entry.record_class.stub(:database_now, pending.expires_at) { RpStepUpCallback.call(**callback) }
          else
            RpStepUpCallback.call(**callback)
          end

        assert_nil RpStepUpCallback.call(**callback)
        return_target
      end
    stubs.verify_stubbed_calls
    step_up_result(entry, rp_session, snapshot, target, claims, actor, access_state)
  end

  def step_up_result(entry, original_session, snapshot, target, claims, actor, access_state)
    session = original_session
    if target.is_a?(RpStepUpEvidenceInstaller::Rotation)
      session = target.session
      target = target.return_target
      access_state = build_access_state(
        entry, session, issuer: claims.fetch(:iss), subject: claims.fetch(:sub), sid: claims.fetch(:sid),
      )
    end
    { session:, original_session:, session_attributes: snapshot, claims:, target:, actor:, access_state: }
  end

  def clear_visa_discovery_and_keys(issuer)
    OidcOpDiscoveryClient::CACHE.delete(issuer)
    OidcOpJwksClient::CLIENTS.delete("#{issuer}/.well-known/jwks.json")
  end

  def revoke_step_up_session(revocation, cell, session, claims)
    case revocation
    when :sign_out

      assert session.revoke_for_sign_out!
    when :backchannel_logout
      apply_backchannel_logout(cell, claims.fetch(:iss), claims.fetch(:sid))
    when :session_revocation
      session.update!(revoked_at: Time.current)
    end
  end

  def apply_backchannel_logout(cell, issuer, sid)
    now = Time.current.to_i
    payload = {
      "iss" => issuer,
      "aud" => [cell.client_id],
      "sid" => sid,
      "iat" => now,
      "exp" => now + 120,
      "jti" => SecureRandom.uuid,
      "events" => { OidcOpLogoutTokenVerifier::EVENT => {} },
    }

    assert_equal :revoked, RpCellSessionRevoker.call(cell:, payload:)
  end

  def avatar_transfer_arguments(realm, actor, session, evidence)
    source = BaseSelectorBootstrapAuthority.call(surface: realm.to_sym, principal: actor)
    target_realm = (realm == "app") ? "org" : "app"
    target_actor = create_actor(target_realm, advanced: false)
    target = BaseSelectorBootstrapAuthority.call(surface: target_realm.to_sym, principal: target_actor)
    avatar = source.avatar || AvatarProvisioning::Create.call(
      actor:, subject_type: :agent, subject: source.account,
      avatar_params: { moniker: "Transfer Avatar" }, handle_params: { handle: "transfer-#{actor.public_id.downcase}" },
      owner_surface: realm, owner_collective_public_id: source.collective.public_id,
    ).avatar
    inputs = [
      realm, actor.public_id, source.account.public_id, avatar.public_id, target_realm, target.collective.public_id,
    ]
    {
      actor:,
      surface: realm,
      subject_public_id: source.account.public_id,
      avatar_public_id: avatar.public_id,
      target_surface: target_realm,
      target_collective_public_id: target.collective.public_id,
      idempotency_key: SecureRandom.uuid,
      request_fingerprint: Digest::SHA256.hexdigest(["avatar_transfer", *inputs].join("\0")),
      step_up_token: session,
      step_up_evidence: evidence,
    }
  end

  def create_actor(realm, advanced:)
    if realm == "app"
      mode = advanced ? SecurityModeConfigurable::ADVANCED : SecurityModeConfigurable::NORMAL
      Client.create!(
        security_mode_id: mode, status_id: ClientStatus::ACTIVE,
        visibility_id: ClientVisibility::USER,
      )
    else
      Operator.create!(
        security_mode_id: SecurityModeConfigurable::ADVANCED, status_id: OperatorStatus::ACTIVE,
        visibility_id: OperatorVisibility::STAFF,
      )
    end
  end

  def build_access_state(entry, rp_session, issuer:, subject:, sid:)
    binding = entry.binding_class.includes(identity_binding: :principal).find(rp_session.op_session_binding_id)
    BrowserRpAuthentication::AccessState.new(
      status: :valid, resource: binding.identity_binding.principal, rp_session:, security_context: nil,
      payload: {
        "iss" => issuer,
        "sub" => subject,
        "sid" => sid,
        "client_id" => entry.cell.client_id,
        "aud" => [OidcClientRegistry.find!(entry.cell.client_id).aud],
        AuthenticationContextValue::CLAIM => AuthenticationContextValue::NORMAL_KEY,
      },
    )
  end

  def visa_claims(entry, actor, issuer:, subject:, sid:)
    now = Time.current.to_i
    claims = {
      iss: issuer,
      sub: subject,
      sid:,
      aud: [entry.cell.client_id],
      jti: SecureRandom.uuid,
      exp: now + 240,
      iat: now,
      nbf: now,
      auth_time: now,
      acr: StepUpEvidenceResolver::STEP_UP_ACR,
      amr: ["passkey"],
      typ: "id-token+jwt",
      act: entry.resource_type,
    }
    claims[:authentication_epoch] = actor.authentication_epoch if actor.is_a?(Client)
    claims
  end

  def mfa_failure_stubs(issuer, claims, fields, failure)
    if failure == "invalid_id_token"
      return visa_http_stubs(issuer, claims.merge(acr: "urn:wrong-acr"), fields, cancel: false, timeout: false)
    end

    stubs = visa_http_stubs(issuer, claims, fields, cancel: true, timeout: false)
    stubs.post("#{issuer}/oauth/token") { [400, {}, JSON.generate(error: failure)] } if failure == "invalid_grant"
    stubs
  end

  def visa_http_stubs(issuer, claims, fields, cancel:, timeout:, omit_claim: nil, issue_refresh: true, &during_exchange)
    key = OpenSSL::PKey::RSA.generate(3072)
    jwk = JitSecurityJwtJwk.export_public(key, kid: "step-up-test")
    Faraday::Adapter::Test::Stubs.new do |stub|
      stub.get("#{issuer}/.well-known/openid-configuration") do
        json_response(
          issuer:, authorization_endpoint: "#{issuer}/oauth/authorize",
          pushed_authorization_request_endpoint: "#{issuer}/oauth/par",
          token_endpoint: "#{issuer}/oauth/token", jwks_uri: "#{issuer}/.well-known/jwks.json",
          end_session_endpoint: "#{issuer}/oidc/logout",
        )
      end
      stub.post("#{issuer}/oauth/par") do |request|
        fields.replace(URI.decode_www_form(request.body).to_h)
        [201, {}, JSON.generate(request_uri: "urn:ietf:params:oauth:request_uri:#{"a" * 43}", expires_in: 59)]
      end
      next if cancel

      stub.post("#{issuer}/oauth/token") do
        raise Faraday::TimeoutError if timeout

        during_exchange&.call
        payload = { nonce: fields.fetch("nonce"), **claims }
        payload.delete(omit_claim)
        token = JWT.encode(payload, key, "PS256", { typ: "id-token+jwt", kid: "step-up-test" })
        response = { id_token: token, token_type: "DPoP", access_token: "unused" }
        if issue_refresh && claims.fetch(:aud).include?(RpBaseAppSession::CLIENT_ID)
          response.merge!(refresh_token: "new-rp-refresh-fixture", refresh_token_expires_in: 1800)
        end
        json_response(**response)
      end
      stub.get("#{issuer}/.well-known/jwks.json") { json_response(keys: [jwk]) } unless timeout || omit_claim == :iss
    end
  end

  def json_response(**body)
    [200, {}, JSON.generate(body)]
  end
end

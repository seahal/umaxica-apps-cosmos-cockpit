# typed: false
# frozen_string_literal: true

require "test_helper"
require_relative "../support/avatar_test_factory"
require "active_record/testing/query_assertions"

# A protected RP resource returns the RFC 9470 challenge only after its resource policy allows the
# request. Document requests redirect to verification; scripted requests get localized text.
class StepUpRequiredResponseShapeTest < ActionDispatch::IntegrationTest
  include ActiveRecord::Assertions::QueryAssertions

  self.fixture_table_names = []

  STEP_UP_CHALLENGE_HEADER = 'Bearer error="insufficient_user_authentication", ' \
                             'error_description="step-up authentication is required", ' \
                             'acr_values="https://visa.umaxica.app/acr/reauthentication", max_age="300"'

  setup do
    @test_client = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL,
      status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
      birthdate: Date.new(1990, 1, 1),
    )
    ClientPasskey.create!(
      user: @test_client,
      webauthn_id: "step-up-response-client-#{SecureRandom.hex(8)}",
      public_key: "step-up-response-client-public-key",
      sign_count: 0,
      description: "Step-up response test Passkey",
      status_id: ClientPasskeyStatus::ACTIVE,
    )
    @test_operator = Operator.create!(
      security_mode_id: SecurityModeConfigurable::ADVANCED,
      status_id: OperatorStatus::ACTIVE,
      visibility_id: OperatorVisibility::STAFF,
    )
    2.times do |index|
      OperatorPasskey.create!(
        staff: @test_operator,
        webauthn_id: "step-up-response-#{index}-#{SecureRandom.hex(8)}",
        external_id: SecureRandom.uuid,
        public_key: "step-up-response-public-key-#{index}",
        sign_count: 0,
        description: "Step-up response test Passkey #{index + 1}",
        status_id: OperatorPasskeyStatus::ACTIVE,
      )
    end
  end

  unavailable_writes = [
    ["telephones", "update", :patch], ["telephones", "destroy", :delete],
  ]
  # Email removal is available (specs/base-app-email-removal/spec.md); its Step-Up and refusal paths
  # are covered by test/controllers/base/app/identity/credential_lists_test.rb and
  # test/operations/base_app_email_removal_committer_test.rb.
  unavailable_writes.product(%i(configured eligible recovery)).each do |(kind, action, verb), state|
    test "APP #{kind} #{action} remains read-only after its Step-Up gate for #{state} clients" do
      host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
      actor = actor_for_step_up_state(state)
      controller, record = unavailable_write_target(kind, actor, state)
      declaration = controller.step_up_declarations.fetch(action)
      path = "/identity/#{kind}"
      path += "/new" if action == "new"
      path += "/#{record&.public_id || PublicId.generate}" if %w(update destroy).include?(action)
      headers = addition_headers(actor, host)
      url = "https://#{host}#{path}?ri=jp"
      process(verb, url, headers:)

      if kind == "totps" && state == :eligible
        assert_response :not_found
        next
      end

      assert_not declaration.fetch(:bootstrap)
      assert_plain_text_challenge
      assert_equal declaration.fetch(:scope), response.headers["X-Step-Up-Scope"]
      evidence = install_step_up_evidence("base-app-ww", headers:, return_target: path, age: 301)
      process(verb, url, headers:)

      assert_plain_text_challenge
      evidence.update!(auth_time: RpBaseAppRecord.database_now.to_i)
      original = record&.attributes
      process(verb, url, headers:)

      unavailable_statuses = { "telephones" => :success }

      assert_response unavailable_statuses.fetch(kind, :unprocessable_content)
      assert_equal original, record.reload.attributes if record

      assert_equal "base/app/identity/credential_form", inertia_component
    end
  end

  test "an APP document redirects to verification only for its own existing Passkey" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    headers = as_user_headers(@test_client, host:).merge(
      "Accept" => "text/html", "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document",
    )
    passkey = @test_client.client_passkeys.active.sole

    get base_app_identity_passkeys_url(ri: "jp", host:), headers: headers

    assert_response :success
    assert_includes response.body, passkey.public_id

    get base_app_identity_passkey_url(SecureRandom.alphanumeric(21), ri: "jp", host:), headers: headers

    assert_response :not_found
    assert_nil response.location
    assert_nil response.headers["WWW-Authenticate"]

    path = base_app_identity_passkey_path(passkey.public_id)
    get base_app_identity_passkey_url(passkey.public_id, ri: "jp", host:), headers: headers

    assert_document_redirect_to_entry(
      base_app_verification_path(return_target: path, scope: "settings_passkey", ri: "jp"), path, headers:,
    )

    install_step_up_evidence("base-app-ww", headers:, return_target: path)
    get base_app_identity_passkey_url(passkey.public_id, ri: "jp", host:), headers: headers

    assert_response :success
    assert_equal "base/app/identity/passkeys/show", inertia_page.fetch("component")
  end

  credential_views = %w(emails telephones secrets).product(%w(index show edit), %i(configured eligible recovery))
  credential_views.each do |kind, action, state|
    test "APP #{kind} #{action} withholds the credential without current step-up for #{state} clients" do
      host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
      actor = actor_for_step_up_state(state)
      record, value, controller = protected_credential(kind, actor)
      scope = controller.step_up_declarations.fetch(action).fetch(:scope)
      path = "/identity/#{kind}"
      path += "/#{record.public_id}" unless action == "index"
      path += "/edit" if action == "edit"
      headers = as_user_headers(actor, host:)

      get "https://#{host}#{path}?ri=jp", headers: headers.merge(
        "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document",
      )

      assert_redirected_to base_app_verification_path(return_target: path, scope:, ri: "jp")
      assert_not_includes response.body, value

      get "https://#{host}#{path}?ri=jp", headers: headers.merge(
        "Sec-Fetch-Mode" => "cors", "Sec-Fetch-Dest" => "empty",
      )

      assert_plain_text_challenge
      assert_not_includes response.body, value

      evidence = install_step_up_evidence("base-app-ww", headers:, return_target: path, age: 301)
      script_headers = headers.merge("Sec-Fetch-Mode" => "cors", "Sec-Fetch-Dest" => "empty")
      get("https://#{host}#{path}?ri=jp", headers: script_headers)

      assert_plain_text_challenge
      assert_not_includes response.body, value

      evidence.update!(auth_time: RpBaseAppRecord.database_now.to_i)
      get("https://#{host}#{path}?ri=jp", headers: script_headers)

      assert_response :success
      assert_nil response.headers["WWW-Authenticate"]
    end
  end

  {
    "emails" => Base::App::Identity::EmailsController,
    "passkeys" => Base::App::Identity::PasskeysController,
    "totps" => Base::App::Identity::TotpsController,
  }.each do |kind, controller|
    { "new" => :get, "create" => :post }.each do |action, verb|
      test "APP #{kind} #{action} applies its declared first-method exemption without creating credentials" do
        declaration = controller.step_up_declarations.fetch(action)

        assert declaration.fetch(:bootstrap)
        scope = declaration.fetch(:scope)
        host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
        path = "/identity/#{kind}#{"/new" if action == "new"}"
        configured = addition_headers(@test_client, host)
        eligible = actor_for_step_up_state(:eligible)
        recovery = actor_for_step_up_state(:recovery)

        assert_no_difference ["ClientPasskey.count", "ClientEmail.count", "ClientTotpCredential.count",
                              "ClientFirstMethodEnrollment.count", "RpPasskeyEnrollment.count",] do
          if %w(emails totps).include?(kind)
            [configured, addition_headers(eligible, host), addition_headers(recovery, host)].each do |headers|
              process(verb, "https://#{host}#{path}?ri=jp", headers:)

              assert_response :see_other
              assert_match(%r{/identity/#{kind.singularize}/enrollment/new}, response.location)
            end
            next
          end

          process(verb, "https://#{host}#{path}?ri=jp", headers: configured)

          assert_plain_text_challenge
          assert_equal scope, response.headers["X-Step-Up-Scope"]
          evidence = install_step_up_evidence("base-app-ww", headers: configured, return_target: path, age: 301)
          process(verb, "https://#{host}#{path}?ri=jp", headers: configured)

          assert_plain_text_challenge
          evidence.update!(auth_time: RpBaseAppRecord.database_now.to_i)
          process(verb, "https://#{host}#{path}?ri=jp", headers: configured)

          assert_response((kind == "passkeys") ? :see_other : :success)
          eligible_headers = addition_headers(eligible, host)
          process(verb, "https://#{host}#{path}?ri=jp", headers: eligible_headers)

          assert_response :see_other
          eligible_evidence = install_step_up_evidence(
            "base-app-ww", headers: eligible_headers, return_target: path, age: 301,
          )
          process(verb, "https://#{host}#{path}?ri=jp", headers: eligible_headers)

          assert_response :see_other
          eligible_evidence.update!(auth_time: RpBaseAppRecord.database_now.to_i)
          process(verb, "https://#{host}#{path}?ri=jp", headers: eligible_headers)

          assert_response :see_other
          recovery_headers = addition_headers(recovery, host)
          process(verb, "https://#{host}#{path}?ri=jp", headers: recovery_headers)

          assert_response :unprocessable_content
          assert_includes response.body, I18n.t("auth.step_up.recovery_required")
          recovery_evidence = install_step_up_evidence(
            "base-app-ww", headers: recovery_headers, return_target: path, age: 301,
          )
          process(verb, "https://#{host}#{path}?ri=jp", headers: recovery_headers)

          assert_response :unprocessable_content
          recovery_evidence.update!(auth_time: RpBaseAppRecord.database_now.to_i)
          process(verb, "https://#{host}#{path}?ri=jp", headers: recovery_headers)

          assert_response :unprocessable_content
          assert_includes response.body, I18n.t("auth.step_up.recovery_required")
        end
      end
    end
  end

  test "the App passkey ceremony refuses recovery clients even with current Step-Up evidence" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    actor = actor_for_step_up_state(:recovery)
    headers = addition_headers(actor, host)
    path = new_base_app_identity_passkey_enrollment_path(ri: "jp")
    install_step_up_evidence("base-app-ww", headers:, return_target: "/identity/passkeys")

    assert_no_difference "RpPasskeyEnrollment.count" do
      get("https://#{host}#{path}", headers:)

      assert_response :unprocessable_content
      assert_includes response.body, I18n.t("auth.step_up.recovery_required")
      post(base_app_identity_passkey_enrollment_url(host:, protocol: "https", ri: "jp"), headers:)

      assert_response :unprocessable_content
      assert_includes response.body, I18n.t("auth.step_up.recovery_required")
    end
  end

  test "a Secret-established App session cannot bootstrap credential additions" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    headers = addition_headers(actor_for_step_up_state(:eligible), host)
    session_ref = Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).fetch(
      OidcRpBrowserCredentialContract::SESSION_COOKIE,
    )
    session = RpBaseAppSession.find_by!(public_id: session_ref)
    RpBaseAppSessionAuthenticationEvidence.find_by!(rp_session: session).update!(amr: ["secret"])

    %w(email passkey totp).each do |kind|
      assert_no_difference ["ClientFirstMethodEnrollment.count", "RpPasskeyEnrollment.count"] do
        get("https://#{host}/identity/#{kind}/enrollment/new?ri=jp", headers:)

        assert_response :unprocessable_content
        assert_includes response.body, I18n.t("auth.step_up.unavailable.resign_in")

        post("https://#{host}/identity/#{kind}/enrollment?ri=jp", headers:)

        assert_response :unprocessable_content
        assert_includes response.body, I18n.t("auth.step_up.unavailable.resign_in")
      end
    end
  end

  test "an APP Inertia request receives a challenge without external navigation" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    headers = as_user_headers(@test_client, host:).merge(
      "Accept" => "text/html", "X-Inertia" => "true", "X-Inertia-Version" => InertiaRails.configuration.version,
    )
    passkey = @test_client.client_passkeys.active.sole

    get base_app_identity_passkey_url(passkey.public_id, ri: "jp", host:), headers: headers

    assert_plain_text_challenge
  end

  test "APP birthdate and passkey detail each resolve the canonical client once" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    headers = as_user_headers(@test_client, host:).merge(
      "Accept" => "text/html", "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document",
    )
    passkey = @test_client.client_passkeys.active.sole
    urls = [
      base_app_identity_birthdate_url(ri: "jp", host:),
      base_app_identity_passkey_url(passkey.public_id, ri: "jp", host:),
    ]

    urls.each do |url|
      assert_queries_match(/SELECT "clients"\.\* FROM "clients" WHERE "clients"\."public_id" =/, count: 1) do
        get url, headers: headers
      end

      assert_response :see_other
      assert_nil response.headers["WWW-Authenticate"]
    end
  end

  test "ORG documents redirect to verification for Passkey and birthdate details" do
    host = ENV.fetch("PUBLIC_BASE_STAFF_URL")
    headers = as_staff_headers(@test_operator, host:).merge(
      "Accept" => "text/html", "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "document",
    )
    passkey = @test_operator.operator_passkeys.active.first

    get base_org_identity_passkeys_url(ri: "jp", host:), headers: headers

    assert_response :success
    @test_operator.operator_passkeys.active.each do |active_passkey|
      assert_includes response.body, active_passkey.external_id
    end

    get base_org_identity_passkey_url(SecureRandom.alphanumeric(21), ri: "jp", host:), headers: headers

    assert_response :not_found
    assert_nil response.location
    assert_nil response.headers["WWW-Authenticate"]

    protected_pages = {
      base_org_identity_passkey_path(passkey.external_id) => "base/org/identity/passkeys/show",
      base_org_identity_birthdate_path => "base/org/identity/birthdates/show",
    }
    protected_pages.each_key do |path|
      get "#{path}?ri=jp", headers: headers

      assert_document_redirect_to_entry(base_org_verification_path(return_target: path, ri: "jp"), path, headers:)
    end

    install_step_up_evidence("base-org-ww", headers:, return_target: protected_pages.keys.first)
    protected_pages.each do |path, component|
      get "#{path}?ri=jp", headers: headers

      assert_response :success
      assert_equal component, inertia_page.fetch("component")
    end
  end

  test "an ORG service worker re-fetch receives the plain-text challenge" do
    host = ENV.fetch("PUBLIC_BASE_STAFF_URL")
    headers = as_staff_headers(@test_operator, host:).merge(
      "Accept" => "text/html", "Sec-Fetch-Mode" => "navigate", "Sec-Fetch-Dest" => "empty",
    )

    get base_org_identity_birthdate_url(ri: "jp", host:), headers: headers

    assert_plain_text_challenge
  end

  test "an ORG scripted request receives localized plain text and the challenge" do
    host = ENV.fetch("PUBLIC_BASE_STAFF_URL")
    headers = as_staff_headers(@test_operator, host:).merge(
      "Accept" => "text/html",
      "X-Requested-With" => "XMLHttpRequest",
    )
    passkey = @test_operator.operator_passkeys.active.first

    get base_org_identity_passkey_url(passkey.external_id, ri: "jp", host:), headers: headers

    assert_plain_text_challenge
  end

  test "an APP actor cannot create a withdrawal flow without step-up" do
    actor = Client.create!(
      security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE,
      visibility_id: ClientVisibility::USER,
    )
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    headers = as_user_headers(actor, host:).merge("Accept" => "application/json")

    assert_no_difference "ClientWithdrawalFlow.count" do
      post start_base_app_identity_withdrawal_url(ri: "jp", host:), headers: headers.merge(
        "Sec-Fetch-Mode" => "cors", "Sec-Fetch-Dest" => "empty",
      ), as: :json
    end

    assert_plain_text_challenge
  end

  test "Secret verification rejects a request without server-admitted operation intent" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    headers = addition_headers(actor_for_step_up_state(:configured), host)
    path = "/identity/secrets/new"
    url = "https://#{host}#{base_app_verification_path}"
    assert_no_difference ["ClientSecretIssuance.count", "ClientSecretCredential.count", "RpStepUpState.count"] do
      %i(get post).each do |verb|
        process(verb, url, params: { scope: "settings_secret_credential", return_target: path, ri: "jp" }, headers:)

        assert_response :bad_request
        assert_includes response.headers.fetch("Cache-Control"), "no-store"
      end
    end
  end

  %i(configured eligible recovery).each do |state|
    test "Base App birthdate, social and withdrawal views require current evidence for #{state} clients" do
      host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
      actor = actor_for_step_up_state(state)
      headers = addition_headers(actor, host)
      ClientExternalIdentity.create!(
        client: actor, provider: "google", issuer: "https://accounts.google.com", subject: SecureRandom.uuid,
        audience: "step-up-matrix", verification_authority: "verified-ceremony", verified_at: Time.current,
      )
      targets = [
        [base_app_identity_birthdate_path, Base::App::Identity::BirthdatesController, "show"],
        [base_app_identity_social_path("apple"), Base::App::Identity::SocialController, "show"],
        [edit_base_app_identity_social_path("google"), Base::App::Identity::SocialController, "edit"],
        [new_base_app_identity_withdrawal_path, Base::App::Identity::WithdrawalsController, "new"],
      ]

      assert_declared_view_challenges(targets, host, headers)
      evidence = install_step_up_evidence("base-app-ww", headers:, return_target: "/identity", age: 301)

      assert_declared_view_challenges(targets, host, headers)
      evidence.update!(auth_time: RpBaseAppRecord.database_now.to_i)
      targets.each do |path, _controller, _action|
        get("https://#{host}#{path}?ri=jp", headers:)

        assert_response :success
      end
    end
  end

  %i(configured eligible recovery).each do |state|
    test "Base App withdrawal actions check current evidence before mutating for #{state} clients" do
      host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
      actor = actor_for_step_up_state(state)
      headers = addition_headers(actor, host)
      controller = Base::App::Identity::WithdrawalsController
      path = "/identity/withdrawal"
      targets = [
        [:post, "start"], [:get, "checklist"], [:get, "confirmation"],
        [:post, "confirm"], [:delete, "cancel"],
      ]
      # The preparation check precedes Step-Up on member operations.
      flow = ClientWithdrawalFlow.create!(
        client: actor, status_id: ClientWithdrawalFlowStatus::REQUESTED, began_at: Time.current,
      )
      check_refusals =
        lambda do
          targets.each do |verb, action|
            process(verb, "https://#{host}#{path}/#{action}?ri=jp", headers:)

            assert_plain_text_challenge
            assert_equal controller.step_up_declarations.fetch(action).fetch(:scope),
                         response.headers["X-Step-Up-Scope"]
          end
          assert_equal ClientWithdrawalFlowStatus::REQUESTED, flow.reload.status_id
        end
      check_refusals.call
      evidence = install_step_up_evidence("base-app-ww", headers:, return_target: path, age: 301)
      check_refusals.call
      evidence.update!(auth_time: RpBaseAppRecord.database_now.to_i)
      get("https://#{host}#{path}/checklist?ri=jp", headers:)

      assert_response :success
      get("https://#{host}#{path}/confirmation?ri=jp", headers:)

      assert_includes [200, 422], response.status
      post("https://#{host}#{path}/confirm?ri=jp", headers:)

      assert_response :unprocessable_content
      delete("https://#{host}#{path}/cancel?ri=jp", headers:)

      assert_response :see_other
      post("https://#{host}#{path}/start?ri=jp", headers:)

      assert_response :see_other
    end
  end

  test "session inventory supplies confirmation copy without putting action URLs in Inertia history" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    actor = actor_for_step_up_state(:configured)
    headers = addition_headers(actor, host)
    browser_rp_session_for(actor, client_id: "base-app-ww", host:, session_public_id: SecureRandom.uuid)
    path = "https://#{host}#{base_app_identity_sessions_path(ri: "jp")}"

    get(path, headers:)

    assert_response :success
    props = inertia_props

    assert_predicate props.fetch("sign_out_confirmation"), :present?
    assert_predicate props.fetch("sign_out_all_confirmation"), :present?
    assert_predicate props.fetch("cancel_label"), :present?

    get(path, headers: headers.merge("Accept" => "application/json"))

    assert_response :success
    inventory = response.parsed_body
    action_urls = inventory.fetch("sessions").filter_map { |row| row.fetch("sign_out_url") }
    action_urls << inventory.fetch("sign_out_all_url")

    assert_equal 2, action_urls.size
    action_urls.each do |url|
      assert_predicate url, :present?
      assert_not_includes props.to_json, url
    end
  end

  %i(configured eligible recovery).each do |state|
    test "ending one or all other sessions uses current evidence for #{state} clients" do
      host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
      actor = actor_for_step_up_state(state)
      headers = addition_headers(actor, host)
      other_sessions =
        Array.new(2) do
          browser_rp_session_for(actor, client_id: "base-app-ww", host:, session_public_id: SecureRandom.uuid)
        end
      purpose = RpBaseAppSession::SIGN_OUT_REFERENCE_PURPOSE
      targets = {
        "destroy_one" => sign_out_base_app_session_path(other_sessions.first.signed_id(purpose:)),
        "destroy" => base_app_other_sessions_path,
      }
      declarations = Base::App::Identity::SessionsController.step_up_declarations

      targets.each do |action, path|
        assert_declared_mutation_challenge(:delete, path, host, headers, declarations.fetch(action))
      end
      evidence = install_step_up_evidence("base-app-ww", headers:, return_target: "/identity/sessions", age: 301)

      targets.each do |action, path|
        assert_declared_mutation_challenge(:delete, path, host, headers, declarations.fetch(action))
      end
      other_sessions.each { |session| assert_nil session.reload.revoked_at }

      evidence.update!(auth_time: RpBaseAppRecord.database_now.to_i)
      targets.each_value do |path|
        delete("https://#{host}#{path}?ri=jp", headers:)

        assert_response :see_other
      end
      other_sessions.each { |session| assert_predicate session.reload.revoked_at, :present? }
    end
  end

  %i(configured eligible recovery).each do |state|
    test "Avatar transfer writes refuse unavailable owner authority for #{state} clients" do
      host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
      actor = actor_for_step_up_state(state)
      headers = as_user_headers(actor, host:)
      params = avatar_persona_params(actor)
      collection = "/api/v0/avatar/app/ownership-transfers"
      selected_avatar = Avatar.find_by!(public_id: params.fetch(:avatar_public_id))
      collective = selected_avatar.current_ownership_period.owner_collective_public_id
      incoming = pending_avatar_transfer(actor, from: ["org", PublicId.generate], to: ["app", collective])
      outgoing = pending_avatar_transfer(actor, from: ["app", collective], to: ["org", PublicId.generate])
      targets = {
        "create" => collection,
        "accept" => "#{collection}/#{incoming.public_id}/accept",
        "cancel" => "#{collection}/#{outgoing.public_id}/cancel",
      }
      declarations = Base::App::Api::V0::Avatar::AvatarOwnershipTransfersController.step_up_declarations
      check =
        lambda do
          assert_no_difference "AvatarOwnershipTransfer.count" do
            targets.each do |action, path|
              assert_not declarations.fetch(action).fetch(:bootstrap)
              post("https://#{host}#{path}", params:, headers:, as: :json)

              assert_response :service_unavailable
              assert_nil response.location
            end
          end
        end
      check.call
      evidence = install_step_up_evidence("base-app-ww", headers:, return_target: "/identity", age: 301)
      check.call
      evidence.update!(auth_time: RpBaseAppRecord.database_now.to_i)
      get("https://#{host}#{base_app_identity_birthdate_path}?ri=jp", headers:)

      assert_response :success
      check.call

      assert_equal "pending", incoming.reload.state
      assert_equal "pending", outgoing.reload.state
    end
  end

  %w(email totp passkey).product(%i(configured eligible recovery)).each do |kind, state|
    test "the existing #{kind} enrollment entry respects evidence and eligibility for #{state} clients" do
      host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
      headers = addition_headers(actor_for_step_up_state(state), host)
      if kind == "passkey"
        new_path = new_base_app_identity_passkey_enrollment_path
        create_path = base_app_identity_passkey_enrollment_path
      elsif kind == "email"
        new_path = new_base_app_identity_email_enrollment_path
        create_path = base_app_identity_email_enrollment_path
      else
        new_path = new_base_app_identity_totp_enrollment_path
        create_path = base_app_identity_totp_enrollment_path
      end

      check =
        lambda do |age|
          if state == :configured && age != 0
            scope = { "email" => "settings_email_add",
                      "totp" => "settings_totp_add",
                      "passkey" => "settings_passkey_add", }.fetch(kind)

            assert_declared_mutation_challenge(:get, new_path, host, headers, { scope: })
            assert_declared_mutation_challenge(:post, create_path, host, headers, { scope: })
          else
            get("https://#{host}#{new_path}?ri=jp", headers:)

            expected = (state == :recovery) ? :unprocessable_content : :success

            assert_response expected
            if state == :recovery
              assert_no_difference ["ClientFirstMethodEnrollment.count", "RpPasskeyEnrollment.count"] do
                post("https://#{host}#{create_path}?ri=jp", headers:)

                assert_response expected
              end
            else
              post("https://#{host}#{create_path}?ri=jp", headers:)

              assert_response :see_other
              assert_predicate response.location, :present?
            end
          end
        end
      check.call(nil)
      evidence = install_step_up_evidence("base-app-ww", headers:, return_target: new_path, age: 301)
      check.call(301)
      evidence.update!(auth_time: RpBaseAppRecord.database_now.to_i)
      check.call(0)
    end
  end

  %i(configured eligible recovery).each do |state|
    test "social unlink challenges before writing for #{state} clients" do
      host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
      actor = actor_for_step_up_state(state)
      headers = addition_headers(actor, host)
      identity = ClientExternalIdentity.create!(
        client: actor, provider: "google", issuer: "https://accounts.google.com", subject: SecureRandom.uuid,
        audience: "step-up-matrix", verification_authority: "verified-ceremony", verified_at: Time.current,
      )
      path = base_app_identity_social_path("google")
      declaration = Base::App::Identity::SocialController.step_up_declarations.fetch("destroy")

      assert_no_difference "ClientSocialAuditOutbox.count" do
        assert_declared_mutation_challenge(:delete, path, host, headers, declaration)
        install_step_up_evidence("base-app-ww", headers:, return_target: path, age: 301)

        assert_declared_mutation_challenge(:delete, path, host, headers, declaration)
      end
      assert_nil identity.reload.released_at
    end
  end

  %i(configured eligible recovery).each do |state|
    test "social link starts only with a form token and current evidence for #{state} clients" do
      flag = :base_app_google_link_available
      was_enabled = Flipper.enabled?(flag)
      original_forgery = ActionController::Base.allow_forgery_protection
      host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
      host!(host)
      https!
      headers = addition_headers(actor_for_step_up_state(state), host)
      Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).each { |key, value| cookies[key] = value }
      Flipper.enable(flag)
      ActionController::Base.allow_forgery_protection = true
      request_headers = headers.except("Cookie", "HTTP_COOKIE").merge("Origin" => "https://#{host}")
      get("https://#{host}/identity?ri=jp", headers: request_headers)

      assert_response :success
      token = css_select('meta[name="csrf-token"]').sole["content"]
      path = base_app_identity_social_start_path
      url = "https://#{host}#{path}?ri=jp"
      params = { provider: "google", authenticity_token: token }
      declaration = Base::App::Identity::Social::StartsController.step_up_declarations.fetch("create")
      assert_no_difference "RpSocialLinkAttempt.count" do
        post(url, params:, headers: request_headers)

        assert_plain_text_challenge
        assert_equal declaration.fetch(:scope), response.headers["X-Step-Up-Scope"]
      end
      evidence = install_step_up_evidence("base-app-ww", headers:, return_target: "/identity/social/google", age: 301)
      assert_no_difference "RpSocialLinkAttempt.count" do
        post(url, params:, headers: request_headers)

        assert_plain_text_challenge
      end
      evidence.update!(auth_time: RpBaseAppRecord.database_now.to_i)
      assert_difference "RpSocialLinkAttempt.count", 1 do
        post(url, params:, headers: request_headers)

        assert_response :see_other
        assert_equal "/social/link_start", URI.parse(response.location).path
      end
    ensure
      ActionController::Base.allow_forgery_protection = original_forgery
      Flipper.disable(flag) unless was_enabled
    end
  end

  %i(configured eligible recovery).each do |state|
    test "existing credential edits honor declared evidence and record eligibility for #{state} clients" do
      host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
      actor = actor_for_step_up_state(state)
      headers = addition_headers(actor, host)
      email = ClientEmail.create!(user: actor, address: "edit-#{SecureRandom.hex(6)}@example.com")
      passkey = ClientPasskey.active.find_by(user_id: actor.id)
      totp = matrix_totp(actor, state)
      targets = credential_edit_targets(email, passkey, totp)

      assert_edit_matrix(targets, host, headers, current: false)
      evidence = install_step_up_evidence("base-app-ww", headers:, return_target: "/identity", age: 301)

      assert_edit_matrix(targets, host, headers, current: false)
      evidence.update!(auth_time: RpBaseAppRecord.database_now.to_i)

      assert_edit_matrix(targets, host, headers, current: true)
    end
  end

  private

  def matrix_totp(actor, state)
    return if state == :eligible

    ClientTotpCredential.find_by(user_id: actor.id) || ClientTotpCredential.create_for_user!(
      user: actor, title: "Test method", private_key: ROTP::Base32.random_base32,
      user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
    )
  end

  def credential_edit_targets(email, passkey, totp)
    passkey_ref = passkey&.public_id || PublicId.generate
    totp_ref = totp&.public_id || PublicId.generate
    [
      [:patch, :update, Base::App::Identity::EmailsController,
       base_app_identity_email_path(email.public_id), email, { email: { promotional: "0", notifiable: "1" } },],
      [:get, :show, Base::App::Identity::PasskeysController,
       base_app_identity_passkey_path(passkey_ref), passkey, {},],
      [:get, :edit, Base::App::Identity::PasskeysController,
       edit_base_app_identity_passkey_path(passkey_ref), passkey, {},],
      [:patch, :update, Base::App::Identity::PasskeysController,
       base_app_identity_passkey_path(passkey_ref), passkey, { credential: { name: "Test" } },],
      [:delete, :destroy, Base::App::Identity::PasskeysController,
       base_app_identity_passkey_path(passkey_ref), passkey, {},],
      [:get, :show, Base::App::Identity::TotpsController,
       base_app_identity_totp_path(totp_ref), totp, {},],
      [:get, :edit, Base::App::Identity::TotpsController,
       edit_base_app_identity_totp_path(totp_ref), totp, {},],
      [:patch, :update, Base::App::Identity::TotpsController,
       base_app_identity_totp_path(totp_ref), totp, { credential: { name: "Test" } },],
    ]
  end

  def assert_edit_matrix(targets, host, headers, current:)
    targets.each do |verb, action, controller, path, record, params|
      # The passkey removal writer owns its transactions and is tested separately.
      next if action == :destroy && current && record

      process(verb, "https://#{host}#{path}?ri=jp", headers:, params:)
      declaration = controller.step_up_declarations.fetch(action.to_s)
      checks_record_first = controller != Base::App::Identity::TotpsController || action != :show
      if !record && (current || checks_record_first)
        assert_response :not_found
      elsif current
        assert_response((verb == :get) ? :success : :see_other)
      else
        assert_plain_text_challenge
        assert_equal declaration.fetch(:scope), response.headers["X-Step-Up-Scope"]
      end
    end
  end

  def pending_avatar_transfer(actor, from:, to:)
    avatar = Avatar.create!(active_handle: AvatarTestFactory.create_handle!, capability_id: AvatarCapability::NORMAL)
    AvatarOwnershipTransfer.create!(
      avatar:, from_owner_surface: from.first, from_owner_collective_public_id: from.last,
      to_owner_surface: to.first, to_owner_collective_public_id: to.last,
      request_actor_surface: from.first, request_actor_public_id: actor.public_id,
      requested_at: Time.current, expires_at: 1.day.from_now, state: "pending",
    )
  end

  def avatar_persona_params(actor)
    candidate = BaseSelectorAuthority.selection_options(surface: :app, principal: actor).fetch(:accounts).first
    {
      persona: candidate.fetch(:public_id),
      organization_public_id: candidate.dig(:organization, :public_id),
      organization_unit_public_id: candidate.dig(:organization, :unit_public_id),
      avatar_public_id: candidate.dig(:avatar, :public_id),
    }
  end

  def assert_declared_mutation_challenge(verb, path, host, headers, declaration)
    process(verb, "https://#{host}#{path}?ri=jp", headers:)

    assert_plain_text_challenge
    assert_equal declaration.fetch(:scope), response.headers["X-Step-Up-Scope"]
  end

  def assert_declared_view_challenges(targets, host, headers)
    targets.each do |path, controller, action|
      declaration = controller.step_up_declarations.fetch(action)

      assert_not declaration.fetch(:bootstrap)
      get("https://#{host}#{path}?ri=jp", headers:)

      assert_plain_text_challenge
      assert_equal declaration.fetch(:scope), response.headers["X-Step-Up-Scope"]
    end
  end

  public

  test "empty Step-Up methods name the cause at each enrollment entrance and verification" do
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    entrances = %w(passkey totp email telephone)
    fresh = actor_for_step_up_state(:eligible)
    history = actor_for_step_up_state(:recovery)
    secret_headers = addition_headers(actor_for_step_up_state(:eligible), host)
    secret_ref = Rack::Utils.parse_cookies_header(secret_headers.fetch("Cookie")).fetch(
      OidcRpBrowserCredentialContract::SESSION_COOKIE,
    )
    RpBaseAppSessionAuthenticationEvidence.find_by!(rp_session: RpBaseAppSession.find_by!(public_id: secret_ref))
      .update!(amr: ["secret"])

    assert_enrollment_cause(host, entrances, addition_headers(fresh, host), :bootstrap)
    assert_enrollment_cause(host, entrances, addition_headers(history, host), :recovery)
    assert_enrollment_cause(host, entrances, secret_headers, :resign_in)

    locked = actor_for_step_up_state(:eligible)
    now = Time.zone.at(Client.database_now.to_i)
    email = locked.client_emails.create!(
      address: "locked-step-up@example.com", user_email_status_id: ClientEmailStatus::VERIFIED,
      step_up_otp_failures: 5,
    )
    email.update!(binding_finalized_at: now)
    headers = addition_headers(locked, host)
    {
      1 => :email_locked,
      0 => :email_available,
      -1 => :email_available,
    }.each do |offset, cause|
      Client.stub(:database_now, now) do
        email.update!(step_up_otp_locked_until: now + Rational(offset, 1_000_000))

        assert_enrollment_cause(host, entrances, headers, cause)
      end
    end
  end

  def assert_enrollment_cause(host, entrances, headers, cause)
    notice = {
      recovery: I18n.t("auth.step_up.recovery_required"),
      resign_in: I18n.t("auth.step_up.unavailable.resign_in"),
      email_locked: I18n.t("auth.step_up.unavailable.email_locked"),
    }[cause]
    get("https://#{host}/verification?ri=jp&return_target=/identity", headers:)
    if cause == :bootstrap
      assert_includes response.body, I18n.t("auth.step_up.no_available_methods")
    elsif notice
      assert_includes response.body, notice
    else
      assert_not_includes response.body, I18n.t("auth.step_up.unavailable.email_locked")
      assert_not_includes response.body, I18n.t("auth.step_up.recovery_required")
    end
    entrances.each do |kind|
      new_path = public_send(:"new_base_app_identity_#{kind}_enrollment_path", ri: "jp")
      create_path = public_send(:"base_app_identity_#{kind}_enrollment_path", ri: "jp")
      [new_path, create_path].each do |path|
        verb = (path == create_path) ? :post : :get
        if notice
          assert_no_difference ["ClientFirstMethodEnrollment.count", "RpPasskeyEnrollment.count"] do
            process(verb, "https://#{host}#{path}", headers:)
          end
        else
          process(verb, "https://#{host}#{path}", headers:)
        end
        if notice
          assert_response :unprocessable_content
          assert_includes response.body, notice
        else
          assert_not_includes response.body, I18n.t("auth.step_up.recovery_required")
          assert_not_includes response.body, I18n.t("auth.step_up.unavailable.email_locked")
          assert_not_includes response.body, I18n.t("auth.step_up.unavailable.resign_in")
        end
      end
    end
  end

  private

  def unavailable_write_target(kind, actor, state)
    if kind == "totps"
      return [Base::App::Identity::TotpsController, nil] if state == :eligible

      record = ClientTotpCredential.find_by(user_id: actor.id) || ClientTotpCredential.create_for_user!(
        user: actor, title: "Test method", private_key: ROTP::Base32.random_base32,
        user_identity_totp_credential_status_id: ClientTotpCredentialStatus::ACTIVE,
      )
      return [Base::App::Identity::TotpsController, record]
    end

    record, _value, controller = protected_credential(kind, actor)
    [controller, record]
  end

  def actor_for_step_up_state(state)
    return @test_client if state == :configured

    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    if state == :recovery
      ClientTotpCredential.create_for_user!(
        user: actor, title: "Former method", private_key: ROTP::Base32.random_base32,
        user_identity_totp_credential_status_id: ClientTotpCredentialStatus::REVOKED,
      )
    end
    actor
  end

  def addition_headers(actor, host)
    as_user_headers(actor, host:, select_available_app_persona: false).merge(
      "Sec-Fetch-Mode" => "cors", "Sec-Fetch-Dest" => "empty",
    )
  end

  def protected_credential(kind, actor)
    case kind
    when "emails"
      value = "step-up-hidden-#{SecureRandom.hex(6)}@example.com"
      [ClientEmail.create!(user: actor, address: value), value, Base::App::Identity::EmailsController]
    when "telephones"
      value = "+819077710011"
      [ClientTelephone.create!(user: actor, number: value), value, Base::App::Identity::TelephonesController]
    when "secrets"
      now = Client.database_now
      issuance = ClientSecretIssuance.create!(
        client: actor, origin_operation_id: SecureRandom.uuid, origin: "manual", attempt_number: 1,
        browser_session_ref: SecureRandom.alphanumeric(21), planned_count: 1, expires_at: now + 5.minutes,
        presented_at: now - 1.minute, confirmed_at: now,
      )
      value = "Step-Up protected Secret label"
      credential = ClientSecretCredential.create!(
        client: actor, issuance:, name: value, confirmed_at: now,
        password_digest: Argon2::Password.create(SecureRandom.hex(16)),
      )
      [credential, value, Base::App::SecretsController]
    else
      raise ArgumentError, "Unsupported credential kind"
    end
  end

  def inertia_page
    JSON.parse(css_select("script[data-page='app']").sole.text)
  end

  def assert_document_redirect_to_entry(entry_path, return_target, headers:)
    assert_response :see_other
    assert_equal "#{request.base_url}#{entry_path}", response.location
    assert_equal "private, no-store", response.headers.fetch("Cache-Control")
    assert_nil response.headers["WWW-Authenticate"]
    assert_nil response.headers["X-Inertia-Location"]
    assert_empty response.body

    assert_no_queries_match(/\b(?:INSERT INTO|UPDATE|DELETE FROM)\b/i) do
      follow_redirect!(headers:)
    end

    assert_response :success
    assert_predicate request, :get?
    assert_equal "/verification", request.path
    assert_equal return_target, inertia_page.dig("props", "form", "return_target")
  end

  def assert_plain_text_challenge
    assert_response :unauthorized
    assert_equal "text/plain", response.media_type
    assert_equal I18n.t("auth.step_up.challenge.description"), response.body
    assert_equal STEP_UP_CHALLENGE_HEADER, response.headers.fetch("WWW-Authenticate")
    assert_equal "private, no-store", response.headers.fetch("Cache-Control")
    assert_nil response.headers["X-Inertia-Location"]
    assert_nil response.location
  end

  def install_step_up_evidence(client_id, headers:, return_target:, age: 0)
    cell = RpStepUpCellRegistry.fetch(RpCellBinding.for_client(client_id))
    session_id = Rack::Utils.parse_cookies_header(headers.fetch("Cookie")).fetch(
      OidcRpBrowserCredentialContract::SESSION_COOKIE,
    )
    rp_session = cell.session_class.includes(:op_session_binding).find_by!(public_id: session_id)
    now = cell.record_class.database_now
    state = cell.state_class.create!(
      public_id: SecureRandom.alphanumeric(21), rp_session:,
      state_digest: SecureRandom.hex(32), browser_binding_digest: SecureRandom.hex(32),
      nonce_digest: SecureRandom.hex(32), pkce_challenge: SecureRandom.urlsafe_base64(32),
      pkce_verifier_ciphertext: "ciphertext:v1:test-value",
      issuer: rp_session.op_session_binding.issuer, realm: cell.cell.realm.upcase, client_id:, return_target:,
      initiating_generation: rp_session.installed_generation,
      state_id: cell.status_class::PENDING, expires_at: now + 15.minutes,
    )
    evidence_class = (client_id == "base-app-ww") ? RpBaseAppSessionStepUpEvidence : RpBaseOrgSessionStepUpEvidence
    evidence_class.create!(
      rp_session:, rp_step_up_state: state, acr: StepUpEvidenceResolver::STEP_UP_ACR, amr: ["passkey"],
      auth_time: now.to_i - age, id_token_jti_digest: SecureRandom.hex(32),
    )
  end
end

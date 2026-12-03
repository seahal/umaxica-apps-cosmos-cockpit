# frozen_string_literal: true

require "test_helper"

class BaseAppSocialLinkCompletionTest < ActionDispatch::IntegrationTest
  self.use_transactional_tests = false
  self.fixture_table_names = []

  test "one browser can confirm both providers and unlink Google without losing Apple or the session" do
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    BaseAppSocialLinkAvailabilityPolicy::FLAGS.each_value { |flag| Flipper.enable(flag) }
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    sign_in_for_link(actor)
    reserved_owner = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    reserved = ClientExternalIdentity.create!(
      client: reserved_owner, provider: "google", issuer: "https://accounts.google.com", subject: "reserved-google",
      audience: "test.apps.googleusercontent.com", verification_authority: "fixture", verified_at: Time.current,
    )
    refuse_conflicting_candidate(actor, "google", subject: reserved.subject)
    provider_path = base_app_identity_social_path("google", ri: "jp")
    stale_attempt, origin_headers = start_for("google", provider_path)
    pre_unlink_attempt, = start_for("google", provider_path)
    google = confirm_for(actor, "google")

    assert_candidate_refused(actor, stale_attempt, origin_headers, subject: "new-google-subject")
    apple = confirm_for(actor, "apple")

    assert_equal %w(apple google), ClientExternalIdentity.where(client_id: actor.id).order(:provider).pluck(:provider)
    assert_equal ["linked", "linked"], ClientSocialAuditOutbox.where(owner_ref: actor.public_id).pluck(:event_name)

    actor.client_emails.create!(
      address: "#{actor.public_id}@example.com", user_email_status_id: ClientEmailStatus::VERIFIED,
      binding_finalized_at: AppZenithRecord.database_now,
    )
    StepUpEvidenceResolver.stub(:call, Object.new) { get(edit_base_app_identity_social_path("google", ri: "jp")) }

    assert_response :ok
    token = css_select('meta[name="csrf-token"]').sole["content"]
    origin_headers = { "Sec-Fetch-Site" => "same-origin", "Origin" => request.base_url }
    post_with_step_up(
      base_app_identity_social_path("google", ri: "jp"),
      params: { _method: "delete", authenticity_token: token }, headers: origin_headers,
    )

    assert_response :see_other
    assert_equal "unlinked", google.reload.state
    assert google.released_at
    assert_equal "active", apple.reload.state
    assert_nil apple.released_at
    assert_candidate_refused(actor, pre_unlink_attempt, origin_headers, subject: google.subject)
    assert_not ClientExternalIdentity.where(client_id: actor.id, provider: "google").effective_binding.exists?
    assert_predicate RpBaseAppSession.find(@attempt.rp_session_id), :active?
    StepUpEvidenceResolver.stub(:call, Object.new) { get(base_app_identity_social_path("apple", ri: "jp")) }

    assert_response :ok
    replacement = confirm_for(actor, "google")

    assert_not_equal google.id, replacement.id
    assert_equal google.subject, replacement.subject
    assert_equal "unlinked", google.reload.state
  ensure
    BaseAppSocialLinkAvailabilityPolicy::FLAGS.each_value { |flag| Flipper.disable(flag) }
    ActionController::Base.allow_forgery_protection = original
    clean_records(actor, @attempt)
    if reserved_owner
      ClientExternalIdentity.where(client_id: reserved_owner.id).delete_all
      Client.where(id: reserved_owner.id).delete_all
    end
  end

  test "the confirmation rejects another browser, expired attempts and a revoked session" do
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    BaseAppSocialLinkAvailabilityPolicy::FLAGS.each_value { |flag| Flipper.enable(flag) }
    actor = Client.create!(security_mode_id: SecurityModeConfigurable::NORMAL, status_id: ClientStatus::ACTIVE)
    host, auth_cookies = sign_in_for_link(actor)
    provider_path = base_app_identity_social_path("google", ri: "jp")
    attempt, origin_headers = start_for("google", provider_path)
    form, params = confirmation_form(actor, attempt, subject: actor.public_id)

    other = open_session
    other.host!(host)
    other.https!
    auth_cookies.each { |key, value| other.cookies[key] = value }
    other.get(base_app_identity_social_completion_path(flow_id: attempt.public_id, flow_version: 2, ri: "jp"))

    assert_equal 404, other.response.status
    assert_equal "candidate_received", attempt.reload.state
    assert_switched_session_refused(actor, host, attempt, form["action"], params, origin_headers)

    assert_no_difference -> { actor.client_external_identities.count } do
      assert_no_difference -> { ClientSocialAuditOutbox.where(owner_ref: actor.public_id).count } do
        assert_deadline_refused(form["action"], params, origin_headers, attempt.expires_at)
        assert_equal "expired", attempt.reload.state

        later, = start_for("google", provider_path)
        later_form, later_params = confirmation_form(actor, later, subject: actor.public_id)

        assert_deadline_refused(later_form["action"], later_params, origin_headers, later.expires_at + 1.second)

        assert_equal "expired", later.reload.state

        assert_cancellation_return(actor, provider_path)
        assert_ineligible_confirmation_refused(actor, provider_path, origin_headers)

        pending, = start_for("google", provider_path)
        pending_form, pending_params = confirmation_form(actor, pending, subject: actor.public_id)

        assert RpBaseAppSession.find(pending.rp_session_id).revoke_for_sign_out!
        post(pending_form["action"], params: pending_params, headers: origin_headers)

        assert_response :unauthorized
        assert_equal "candidate_received", pending.reload.state
      end
    end
  ensure
    BaseAppSocialLinkAvailabilityPolicy::FLAGS.each_value { |flag| Flipper.disable(flag) }
    ActionController::Base.allow_forgery_protection = original
    clean_records(actor, @attempt)
  end

  private

  def assert_switched_session_refused(actor, host, attempt, action, params, origin_headers)
    cookie_name = OidcRpBrowserCredentialContract::SESSION_COOKIE
    original = cookies[cookie_name]
    new_headers = as_user_headers(
      actor, host:, session_public_id: SecureRandom.uuid, select_available_app_persona: false,
    )
    new_cookie = Rack::Utils.parse_cookies_header(new_headers.fetch("Cookie")).fetch(cookie_name)
    replacement = RpBaseAppSession.find_by!(public_id: new_cookie)
    cookies[cookie_name] = new_cookie
    StepUpEvidenceResolver.stub(:call, Object.new) { get(base_app_identity_social_path("google", ri: "jp")) }

    assert_response :ok
    assert_not_equal attempt.rp_session_id, replacement.id
    assert_no_difference -> { ClientSocialAuditOutbox.where(operation_ref: attempt.public_id).count } do
      post(action, params:, headers: origin_headers)

      assert_response :unprocessable_content
    end
    assert_equal "candidate_received", attempt.reload.state
    assert_not ClientExternalIdentity.exists?(client_id: actor.id)
  ensure
    cookies[cookie_name] = original if cookie_name && original
    if replacement
      RpBaseAppSession.where(id: replacement.id).delete_all
      RpBaseAppOpSessionBinding.where(id: replacement.op_session_binding_id).delete_all
    end
  end

  def assert_cancellation_return(actor, provider_path)
    attempt, = start_for("google", provider_path)
    claims = {
      "attempt_ref" => RpSocialLinkReferencesValue.attempt_reference(attempt.public_id),
      "exp" => RpBaseAppRecord.database_now.to_i + 60,
    }
    RpSocialLinkExchangeOperation.call(claims: claims.merge("operation" => "settings_social_link_admission"))
    result = RpSocialLinkExchangeOperation.call(
      claims: claims.merge(
        "operation" => "settings_social_link_candidate", "sub" => actor.public_id,
        "provider" => "google", "outcome" => "cancelled",
      ),
    )
    flow = result.attributes.fetch(:flow)
    get(
      base_app_identity_social_completion_path(
        flow_id: flow.fetch(:id), flow_version: flow.fetch(:version),
        ri: "jp",
      ),
    )

    assert_redirected_to provider_path
    StepUpEvidenceResolver.stub(:call, Object.new) { follow_redirect! }

    assert_response :ok

    assert_equal I18n.t("base.shared.identity.social_identities.link_refused"), inertia_props.fetch("link_error")
    assert_equal "private, no-store", response.headers.fetch("Cache-Control")
  end

  def assert_ineligible_confirmation_refused(actor, provider_path, origin_headers)
    attempt, = start_for("google", provider_path)
    form, params = confirmation_form(actor, attempt, subject: actor.public_id)
    actor.update!(status_id: ClientStatus::UNVERIFIED_WITH_SIGN_UP)

    assert_predicate actor, :login_allowed?
    assert_not actor.sign_in_allowed?
    post(form["action"], params:, headers: origin_headers)

    assert_response :see_other
    assert_equal "refused", attempt.reload.state
  ensure
    actor.update!(status_id: ClientStatus::ACTIVE)
  end

  def sign_in_for_link(actor)
    host = ENV.fetch("PUBLIC_BASE_SERVICE_URL")
    host!(host)
    https!
    headers = as_user_headers(actor, host:, select_available_app_persona: false)
    auth_cookies = Rack::Utils.parse_cookies_header(headers.fetch("Cookie"))
    auth_cookies.each { |key, value| cookies[key] = value }
    [host, auth_cookies]
  end

  def assert_deadline_refused(path, params, headers, database_time)
    actual_finalizer = RpSocialLinkFinalizer.method(:call)
    at_deadline =
      lambda do |**args|
        RpBaseAppRecord.stub(:database_now, database_time) { actual_finalizer.call(**args) }
      end
    RpSocialLinkFinalizer.stub(:call, at_deadline) do
      post(path, params:, headers:)

      assert_response :see_other
    end
  end

  def refuse_conflicting_candidate(actor, provider, subject:)
    attempt, origin_headers = start_for(provider, base_app_identity_social_path(provider, ri: "jp"))

    assert_candidate_refused(actor, attempt, origin_headers, subject:)
  end

  def assert_candidate_refused(actor, attempt, origin_headers, subject:)
    form, params = confirmation_form(actor, attempt, subject:)
    assert_no_difference -> { actor.client_external_identities.count } do
      assert_no_difference -> { ClientSocialAuditOutbox.where(operation_ref: attempt.public_id).count } do
        post(form["action"], params:, headers: origin_headers)

        assert_response :see_other
      end
    end
    assert_redirected_to base_app_identity_social_path(attempt.provider, ri: "jp")
    StepUpEvidenceResolver.stub(:call, Object.new) { follow_redirect! }

    assert_equal "refused", attempt.reload.state
    assert_equal I18n.t("base.shared.identity.social_identities.link_refused"), inertia_props.fetch("link_error")
    assert_not_includes response.body, subject
  end

  def confirm_for(actor, provider)
    provider_path = base_app_identity_social_path(provider, ri: "jp")
    attempt, origin_headers = start_for(provider, provider_path)
    flow_id = attempt.public_id
    form, params = confirmation_form(actor, attempt, subject: actor.public_id)

    assert_not ClientExternalIdentity.effective_binding.exists?(client_id: actor.id, provider:)
    assert_difference -> { actor.client_external_identities.count }, 1 do
      assert_difference -> { ClientSocialAuditOutbox.where(operation_ref: flow_id).count }, 1 do
        2.times do
          post(form["action"], params:, headers: origin_headers)

          assert_response :see_other
          assert_redirected_to provider_path
        end
      end
    end
    assert_equal "completed", attempt.reload.state
    ClientExternalIdentity.effective_binding.find_by!(client_id: actor.id, provider:)
  end

  def confirmation_form(actor, attempt, subject:)
    flow_id = attempt.public_id
    reference = RpSocialLinkReferencesValue.attempt_reference(flow_id)
    candidate = submit_candidate(actor, attempt.provider, reference, subject:)
    version = candidate.attributes.fetch(:flow).fetch(:version)
    get(base_app_identity_social_completion_path(flow_id:, flow_version: version, ri: "jp"))

    assert_response :ok
    form = css_select("main form").sole
    params = form.css('input[type="hidden"]').to_h { |input| [input["name"], input["value"]] }

    assert_equal candidate.attributes.fetch(:result_ref), params.fetch("result_ref")
    [form, params]
  end

  def start_for(provider, provider_path)
    StepUpEvidenceResolver.stub(:call, Object.new) { get(provider_path) }

    assert_response :ok
    token = css_select('meta[name="csrf-token"]').sole["content"]
    headers = { "Sec-Fetch-Site" => "same-origin", "Origin" => request.base_url }
    post_with_step_up(
      base_app_identity_social_start_path(ri: "jp"), params: { provider:, authenticity_token: token }, headers:,
    )

    assert_response :see_other
    flow_id = URI.decode_www_form(URI.parse(response.location).query).to_h.fetch("flow_id")
    attempt = RpSocialLinkAttempt.find_by!(public_id: flow_id)
    @attempt ||= attempt
    [attempt, headers]
  end

  def post_with_step_up(path, params:, headers:)
    StepUpEvidenceResolver.stub(:call, Object.new) do
      StepUpEvidenceVerifier.stub(:call, true) do
        post(path, params:, headers:)
      end
    end
  end

  def submit_candidate(actor, provider, reference, subject:)
    claims = { "attempt_ref" => reference, "exp" => RpBaseAppRecord.database_now.to_i + 60 }
    admitted = RpSocialLinkExchangeOperation.call(claims: claims.merge("operation" => "settings_social_link_admission"))

    assert_equal "admitted", admitted&.status
    assert_equal actor.public_id, admitted.attributes.fetch(:sub)
    issuer = (provider == "google") ? "https://accounts.google.com" : "https://appleid.apple.com"
    audience = (provider == "google") ? "test.apps.googleusercontent.com" : "test.apple.client"
    RpSocialLinkExchangeOperation.call(
      claims: claims.merge(
        "operation" => "settings_social_link_candidate", "sub" => actor.public_id, "provider" => provider,
        "outcome" => "verified", "provider_issuer" => issuer,
        "provider_subject" => subject, "provider_audience" => audience,
      ),
    )
  end

  def clean_records(actor, attempt)
    return unless actor

    ClientSocialAuditOutbox.where(owner_ref: actor.public_id).delete_all
    ClientExternalIdentity.where(client_id: actor.id).delete_all
    ClientEmail.where(user_id: actor.id).delete_all
    Client.where(id: actor.id).delete_all
    return unless attempt

    session = RpBaseAppSession.find(attempt.rp_session_id)
    anchor = RpBaseAppOpSessionBinding.find(session.op_session_binding_id)
    identity = RpBaseAppIdentityBinding.find(anchor.identity_binding_id)
    RpBaseAppSession.where(id: session.id).delete_all
    RpBaseAppOpSessionBinding.where(id: anchor.id).delete_all
    RpBaseAppIdentityBinding.where(id: identity.id).delete_all
    RpBaseAppPrincipal.where(id: identity.principal_id).delete_all
  end
end

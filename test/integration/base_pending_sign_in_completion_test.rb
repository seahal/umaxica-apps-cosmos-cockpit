# frozen_string_literal: true

require "test_helper"
require_relative "../support/rp_cell_session_helper"

class BasePendingSignInCompletionTest < ActionDispatch::IntegrationTest
  include RpCellSessionHelper

  fixtures :clients, :operators

  { app: :clients, org: :operators }.each do |realm, fixture|
    test "#{realm} callback installs only the pending host cookie before selection" do
      actor = public_send(fixture, :one)
      host! ENV.fetch((realm == :app) ? "PUBLIC_BASE_SERVICE_URL" : "PUBLIC_BASE_STAFF_URL")
      https!
      origin = visa_origin(realm)
      visa = BaseFapiVisaClient.new(origin:, realm:)
      handle = SecureRandom.urlsafe_base64(32)
      state = SecureRandom.urlsafe_base64(32)
      model = RpLoginAttemptPersistence.model_for(realm)
      attempt = create_login_attempt(
        model:, origin:, handle:, status: "pending", state_digest: Digest::SHA256.digest(state), sender: visa.sender,
      )
      cookies[BaseFapiSlotCookieValue::NAME] = handle
      code = "p_#{PublicId.generate}"
      reservation = PublicId.generate
      redeem =
        lambda do |**fields|
          assert_equal code, fields.fetch(:code)
          assert_equal attempt.verifier, fields.fetch(:verifier)
          {
            "reservation" => reservation,
            "subject" => actor.public_id,
            "deadline_at" => (attempt.expires_at + 10.seconds).iso8601(6),
            "revision" => 0,
          }
        end
      enabled = FeatureFlags.method(:enabled?)
      feature =
        lambda do |name, *arguments, **options|
          name == :base_sign_in_completion_available || enabled.call(name, *arguments, **options)
        end

      FeatureFlags.stub(:enabled?, feature) do
        BaseFapiVisaClient.stub(:new, visa) do
          visa.stub(:redeem_reservation, redeem) do
            get "/oidc/callback", params: { state:, iss: origin.origin, code: }
          end
        end
      end

      assert_response :see_other
      assert_equal "/sign/in/selection/edit", URI(response.location).path
      assert_nil cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      pending_cookie =
        Array(response.headers["Set-Cookie"]).join("\n").lines
          .find { |line| line.start_with?("#{BasePendingSignIn::COOKIE}=") }

      assert_match(/; path=\/;.*secure;.*httponly;.*samesite=lax/i, pending_cookie)
      assert_no_match(/; domain=/i, pending_cookie)
      pending = BaseSignInCompletionWriter.model_for(realm).find_by!(reservation_public_id: reservation)

      assert_equal attempt.expires_at, pending.deadline_at
      assert_equal "selection", pending.state
    end

    [false, true].each do |cancellation_unavailable|
      test "#{realm} frozen callback refuses sign-in with cancellation unavailable=#{cancellation_unavailable}" do
        actor = public_send(fixture, :one)
        actor.update_columns(withdrawal_started_at: Time.current)
        host! ENV.fetch((realm == :app) ? "PUBLIC_BASE_SERVICE_URL" : "PUBLIC_BASE_STAFF_URL")
        https!
        origin = visa_origin(realm)
        visa = BaseFapiVisaClient.new(origin:, realm:)
        handle = SecureRandom.urlsafe_base64(32)
        state = SecureRandom.urlsafe_base64(32)
        attempt = create_login_attempt(
          model: RpLoginAttemptPersistence.model_for(realm), origin:, handle:, status: "pending",
          state_digest: Digest::SHA256.digest(state), sender: visa.sender,
        )
        cookies[BaseFapiSlotCookieValue::NAME] = handle
        reference = PublicId.generate
        reservation = {
          "reservation" => reference,
          "subject" => actor.public_id,
          "deadline_at" => attempt.expires_at.iso8601(6),
          "revision" => 0,
        }
        calls = 0
        cancel =
          lambda do |**fields|
            calls += 1

            assert_equal reference, fields.fetch(:reservation)
            assert_equal 0, fields.fetch(:revision)
            assert_equal attempt.dpop_jkt, fields.fetch(:sender).thumbprint
            raise BaseFapiVisaClient::Unavailable if cancellation_unavailable

            { "reservation" => reference, "outcome" => "cancelled" }
          end
        enabled = FeatureFlags.method(:enabled?)
        feature =
          ->(name, *args, **opts) {
            name == :base_sign_in_completion_available || enabled.call(name, *args, **opts)
          }
        FeatureFlags.stub(:enabled?, feature) do
          BaseFapiVisaClient.stub(:new, visa) do
            visa.stub(:redeem_reservation, reservation) do
              visa.stub(:cancel_reservation, cancel) do
                get "/oidc/callback", params: { state:, iss: origin.origin, code: "p_#{PublicId.generate}" }
              end
            end
          end
        end

        assert_response :forbidden
        assert_equal "凍結されたアカウントです", response.body
        assert_equal 1, calls
        assert_nil cookies[BasePendingSignIn::COOKIE]
        assert_not BaseSignInCompletionWriter.model_for(realm).exists?(reservation_public_id: reference)
      end
    end

    test "#{realm} completion and cancellation converge after the activation revision advances" do
      actor = public_send(fixture, :one)
      host = "base.#{realm}.localhost"
      host! host
      https!
      origin = visa_origin(realm)
      visa = BaseFapiVisaClient.new(origin:, realm:)
      attempt, completion = stage_selection(realm:, actor:, origin:, sender: visa.sender)
      cancel =
        lambda do |**fields|
          # DELETE has accepted the original revision. Let POST's writer step run before Visa replies.
          writer = BaseSignInCompletionWriter.new(realm:)
          activating = writer.begin_activation!(completion:, revision: completion.revision)

          assert_equal "activating", activating.state
          assert_equal completion.revision + 1, activating.revision
          { "reservation" => fields.fetch(:reservation), "outcome" => "cancelled" }
        end

      BaseFapiVisaClient.stub(:new, visa) do
        visa.stub(:cancel_reservation, cancel) do
          delete "/sign/in/completion", params: { revision: completion.revision, ri: "jp" }
        end
      end

      assert_response :see_other
      assert_empty cookies[BasePendingSignIn::COOKIE].to_s
      assert_nil cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      assert_equal "cancelled", attempt.reload.status
      assert_equal "cancelled", completion.reload.state
      assert_nil completion.staging
      assert_nil completion.receipt
    end

    test "#{realm} completion reconciles Visa's cancelled activation decision" do
      actor = public_send(fixture, :one)
      host! "base.#{realm}.localhost"
      https!
      origin = visa_origin(realm)
      visa = BaseFapiVisaClient.new(origin:, realm:)
      attempt, completion = stage_selection(realm:, actor:, origin:, sender: visa.sender)
      activate =
        lambda do |**fields|
          assert_equal "activating", completion.class.find(completion.id).state
          {
            "reservation" => fields.fetch(:reservation),
            "completion" => fields.fetch(:completion),
            "outcome" => "cancelled",
          }
        end
      BaseFapiVisaClient.stub(:new, visa) do
        visa.stub(:activate_reservation, activate) do
          post "/sign/in/completion", params: { revision: completion.revision, ri: "jp" }
        end
      end

      assert_response :conflict
      assert_empty cookies[BasePendingSignIn::COOKIE].to_s
      assert_nil cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      assert_equal "cancelled", attempt.reload.status
      assert_equal "cancelled", completion.reload.state
      assert_nil completion.staging
      assert_nil completion.receipt
    end

    test "#{realm} pending mutations reject before invalid region redirects and after CSRF" do
      actor = public_send(fixture, :one)
      host = ENV.fetch((realm == :app) ? "PUBLIC_BASE_SERVICE_URL" : "PUBLIC_BASE_STAFF_URL")
      host!(host)
      https!
      origin = visa_origin(realm)
      visa = BaseFapiVisaClient.new(origin:, realm:)
      namespace = ((realm == :app) ? Base::App : Base::Org)::Sign::In
      controllers =
        %i(ReviewsController SelectionsController CompletionsController BootstrapsController)
          .map { |name| namespace.const_get(name) }
      guest_controller = ((realm == :app) ? Base::App : Base::Org)::Guest::ExperiencesController
      controllers << guest_controller
      original_csrf = controllers.index_with(&:allow_forgery_protection)
      controllers.each { |controller| controller.allow_forgery_protection = true }
      paths = [
        %i(patch review), %i(patch selection), %i(post completion), %i(delete completion), %i(post bootstrap),
      ]
      get("/guest/experience", params: { ri: "jp" })
      token = response.body[/name="csrf-token" content="([^"]+)"/, 1]

      assert_predicate token, :present?
      same_origin = { "Sec-Fetch-Site" => "same-origin", "Origin" => request.base_url, "X-CSRF-Token" => token }

      paths.each do |verb, route|
        path = "/sign/in/#{route}?ri=invalid"
        public_send(verb, path, headers: { "Sec-Fetch-Site" => "cross-site" })

        assert_response :unprocessable_content
        assert_nil response.location
        public_send(verb, path, headers: same_origin)

        assert_response :unauthorized
        assert_nil response.location
      end

      _, pending = stage_selection(realm:, actor:, origin:, sender: visa.sender)
      reference = cookies[BasePendingSignIn::COOKIE]
      as_rp_cell("base-#{realm}-ww") do
        authenticated =
          if realm == :app
            as_user_headers(actor, host:, select_available_app_persona: false)
          else
            as_staff_headers(actor, host:)
          end
        cookie = OidcRpBrowserCredentialContract::SESSION_COOKIE
        cookies[cookie] = Rack::Utils.parse_cookies_header(authenticated.fetch("Cookie")).fetch(cookie)
        post("/sign/in/completion?ri=invalid", headers: same_origin)

        assert_response :conflict
        assert_nil response.location
        cookies.delete(cookie)
      end

      actor.update_columns(withdrawal_started_at: Time.current)
      paths.each do |verb, route|
        cookies[BasePendingSignIn::COOKIE] = reference
        public_send(verb, "/sign/in/#{route}?ri=invalid", headers: same_origin)

        assert_response :forbidden
        assert_nil response.location
        assert_empty cookies[BasePendingSignIn::COOKIE].to_s
      end

      assert_equal "selection", pending.reload.state
    ensure
      original_csrf&.each { |controller, original| controller.allow_forgery_protection = original }
    end

    test "#{realm} refuses a staged selection whose membership was removed before activation" do
      actor = public_send(fixture, :one)
      host! "base.#{realm}.localhost"
      https!
      origin = visa_origin(realm)
      visa = BaseFapiVisaClient.new(origin:, realm:)
      _, completion, membership = stage_selection(realm:, actor:, origin:, sender: visa.sender)
      membership.destroy!
      unexpected_activation = ->(**) { flunk("Visa activation was called for an ineligible selection") }

      BaseFapiVisaClient.stub(:new, visa) do
        visa.stub(:activate_reservation, unexpected_activation) do
          post "/sign/in/completion", params: { revision: completion.revision, ri: "jp" }
        end
      end

      assert_response :unprocessable_content
      assert_nil cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      assert_equal "selection", completion.reload.state
    end

    test "#{realm} commits the selected session and keeps it when Experience application fails" do
      actor = public_send(fixture, :one)
      host = "base.#{realm}.localhost"
      host! host
      https!
      origin = visa_origin(realm)
      visa = BaseFapiVisaClient.new(origin:, realm:)
      sender = visa.sender
      attempt, completion = stage_selection(realm:, actor:, origin:, sender:)
      activation = signed_activation(origin:, attempt:, completion:, actor:, realm:)
      report = BaseSignInDispositionOperation::Result.new(
        outcome: "committed", delivery_url: "#{origin.origin}/sign/in/session_delivery?reference=#{"d" * 43}",
      )

      calls = 0
      transport =
        lambda do |**fields|
          assert_equal activation.fetch("reservation"), fields.fetch(:reservation)
          assert_equal activation.fetch("completion"), fields.fetch(:completion)
          assert_equal 0, fields.fetch(:revision)
          assert_equal attempt.dpop_jkt, fields.fetch(:sender).thumbprint
          calls += 1
          raise BaseFapiVisaClient::Unavailable, "Activation response unavailable" if calls == 1

          activation
        end
      reporter =
        lambda do |**fields|
          assert_equal realm, fields.fetch(:realm)
          assert_equal "completed", fields.fetch(:completion).reload.state
          report
        end
      inject_experience_failure = ->(**) { raise ActiveRecord::StatementInvalid, "Experience unavailable" }

      BaseFapiVisaClient.stub(:new, visa) do
        visa.stub(:activate_reservation, transport) do
          with_visa_jwks(origin) do
            BaseSignInExperienceCommitter.stub(:call, inject_experience_failure) do
              BaseSignInDispositionOperation.stub(:call, reporter) do
                payload = { revision: completion.revision, ri: "jp" }
                post "/sign/in/completion", params: payload

                assert_response :service_unavailable
                assert_nil cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
                assert_equal "activating", completion.class.find(completion.id).state

                post "/sign/in/completion", params: payload
              end
            end
          end
        end
      end

      assert_response :see_other
      assert_equal report.delivery_url, response.location
      assert_empty cookies[BasePendingSignIn::COOKIE].to_s
      assert_equal "completed", attempt.reload.status
      completed = completion.class.preload(:staging, receipt: :rp_session).find(completion.id)
      session = completed.receipt.rp_session

      assert_equal session.public_id, cookies[OidcRpBrowserCredentialContract::SESSION_COOKIE]
      assert_predicate session, :selected_actor_context?
      assert_nil completed.staging
      terminal = BaseSignInCompletionWriter.new(realm:).cancel!(completion: completed, visa_cancelled: true)

      assert_equal "completed", terminal.state
      assert_equal completed.revision, terminal.revision
      assert_equal session.id, terminal.receipt.rp_session_id
      refresh_model = (realm == :app) ? RpBaseAppSessionRefreshToken : RpBaseOrgSessionRefreshToken

      assert_equal "fixture-refresh", refresh_model.find_by!(rp_session_id: session.id).refresh_token
    end
  end

  private

  def visa_origin(realm)
    hosts = Rails.configuration.x.boot_config.fetch(:hosts)
    host = ((realm == :app) ? hosts.visa_service : hosts.visa_staff).host
    Oidc::AcmeServiceOrigin.from_configured_host(host, default_scheme: "https")
  end

  def stage_selection(realm:, actor:, origin:, sender:)
    candidate = BaseSelectorBootstrapAuthority.call(surface: realm, principal: actor)
    selection = BaseSelectorAuthority.new(surface: realm, principal: actor, session: nil)
      .selectable_candidates.first.fetch(:public)
    fields = %i(persona_public_id organization_public_id organization_unit_public_id)
    fields.unshift(:avatar_public_id) if realm == :app
    slot = SecureRandom.urlsafe_base64(32)
    reference = SecureRandom.urlsafe_base64(32)
    cookies[BaseFapiSlotCookieValue::NAME] = slot
    cookies[BasePendingSignIn::COOKIE] = reference
    model = RpLoginAttemptPersistence.model_for(realm)
    attempt = create_login_attempt(
      model:, origin:, handle: slot, status: "exchanging", state_digest: SecureRandom.random_bytes(32), sender:,
    )
    writer = BaseSignInCompletionWriter.new(realm:)
    completion = writer.create!(
      attempt:, reservation_public_id: PublicId.generate, subject_ref: actor.public_id,
      browser_reference_digest: Digest::SHA256.digest(reference), deadline_at: attempt.expires_at,
      review_required: false, offered_review: {},
    )
    staged = writer.stage_selection!(
      completion:, revision: completion.revision,
      selection: selection.values_at(*fields),
    )
    [attempt, staged, candidate.account.memberships.current.primary_first.first!]
  end

  def create_login_attempt(model:, origin:, handle:, status:, state_digest:, sender:)
    model.create!(
      client_id: model::CLIENT_ID, issuer: origin.origin, handle_digest: model.handle_digest!(handle),
      state_digest:, nonce: "original-nonce", verifier: "v" * 43, sender_key_version: sender.version,
      dpop_jkt: sender.thumbprint, return_path: "/dashboard", status:, expires_at: model.database_now + 10.minutes,
    )
  end

  def signed_activation(origin:, attempt:, completion:, actor:, realm:)
    now = Time.current.to_i
    sid = PublicId.generate
    common = {
      iss: origin.origin,
      sub: actor.public_id,
      aud: [attempt.client_id],
      sid:,
      iat: now,
      auth_time: now,
      acr: "aal2",
      amr: ["passkey"],
    }
    common[:authentication_epoch] = actor.authentication_epoch if realm == :app
    purpose = BaseSignInActivationVerifier::PURPOSE
    proof = sign(
      common.merge(
        typ: purpose, reservation: completion.reservation_public_id, completion: completion.public_id,
        exp: completion.deadline_at.to_i, jti: PublicId.generate, cnf: { jkt: attempt.dpop_jkt },
      ),
      purpose,
    )
    id_token = sign(
      common.merge(
        typ: "id-token+jwt", act: (realm == :app) ? "client" : "operator", exp: now + 300,
        nbf: now, jti: PublicId.generate, nonce: attempt.nonce,
      ),
      "id-token+jwt",
    )
    {
      "outcome" => "activated",
      "reservation" => completion.reservation_public_id,
      "completion" => completion.public_id,
      "evidence" => proof,
      "id_token" => id_token,
      "refresh_token" => "fixture-refresh",
      "refresh_token_expires_in" => 3600,
    }
  end

  def sign(claims, type)
    JWT.encode(claims, JitSecurityJwtKeyring.private_key_for_active, "PS256", { typ: type, kid: "visa-key" })
  end

  def with_visa_jwks(origin, &)
    key = JitSecurityJwtKeyring.private_key_for_active.public_key
    lookup = OidcOpJwksClient::Lookup.new(status: :found, key:, reason: nil)
    jwks = Struct.new(:record) { def lookup(*) = record }.new(lookup)
    OidcOpDiscoveryClient.stub(:endpoint, "#{origin.origin}/.well-known/jwks.json") do
      OidcOpJwksClient.stub(:for_jwks_uri, jwks, &)
    end
  end
end

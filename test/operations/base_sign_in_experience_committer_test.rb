# frozen_string_literal: true

require "test_helper"
require_relative "../support/rp_cell_session_helper"

class BaseSignInExperienceCommitterTest < ActiveSupport::TestCase
  include RpCellSessionHelper

  self.fixture_table_names = []
  APP_HOST = "base.app.localhost"
  ORG_HOST = "base.org.localhost"

  test "App initializes only from the verified originating browser and retries preserve manual edits" do
    reference = store_browser_values(:app, APP_HOST, { "theme" => "dark" })
    actor = register_client(browser_reference: reference)
    completion = committed_completion(:app, actor)
    arguments = { realm: :app, actor:, review_values: {}, browser_reference: reference, host: APP_HOST, completion: }

    assert_equal :applied, BaseSignInExperienceCommitter.call(**arguments)
    account = AppAccountExperience.find_by!(actor_id: actor.id)

    assert_equal({ "theme" => "dark" }, account.explicit_values)
    assert_equal "applied", AppAccountExperienceInitialization.find_by!(actor_id: actor.id).disposition

    account.update!(explicit_values: { "theme" => "light" })

    assert_equal :unchanged, BaseSignInExperienceCommitter.call(**arguments)
    assert_equal({ "theme" => "light" }, account.reload.explicit_values)
    assert_equal({ "theme" => "dark" }, stored_browser_values(AppBrowserExperience, APP_HOST, reference))
  end

  test "a different App browser records skipped initialization and leaves Experience unset" do
    original = store_browser_values(:app, APP_HOST, { "theme" => "dark" })
    actor = register_client(browser_reference: original)
    current = store_browser_values(:app, APP_HOST, { "theme" => "light" })
    result = BaseSignInExperienceCommitter.call(
      realm: :app, actor:, review_values: {}, browser_reference: current, host: APP_HOST,
      completion: committed_completion(:app, actor),
    )

    assert_equal :skipped, result
    assert_equal "skipped", AppAccountExperienceInitialization.find_by!(actor_id: actor.id).disposition
    assert_not AppAccountExperience.exists?(actor_id: actor.id)
  end

  test "Org reviews differing explicit values and never overwrites a newer account change" do
    actor = Operator.create!(status_id: OperatorStatus::ACTIVE, security_mode_id: SecurityModeConfigurable::NORMAL)
    record = OrgAccountExperience.create!(
      actor_id: actor.id, explicit_values: { "theme" => "system", "language" => "en", "region" => "us" },
    )
    reference = store_browser_values(:org, ORG_HOST, { "theme" => "dark", "language" => "en", "density" => "compact" })
    differences = BaseSignInExperienceCommitter.review_differences(
      realm: :org, actor:, browser_reference: reference, host: ORG_HOST,
    )

    assert_equal({ "theme" => { "account" => "system", "browser" => "dark" } }, differences)
    staged = differences.transform_values { |item| item.merge("decision" => "adopt") }
    completion = committed_completion(:org, actor)
    record.update!(explicit_values: record.explicit_values.merge("theme" => "light"))

    assert_equal :conflict, BaseSignInExperienceCommitter.call(
      realm: :org, actor:, review_values: staged, browser_reference: reference, host: ORG_HOST, completion:,
    )
    assert_equal "light", record.reload.explicit_values.fetch("theme")
    assert_equal "dark", stored_browser_values(OrgBrowserExperience, ORG_HOST, reference).fetch("theme")
  end

  test "committed disposition confines delivery to the exact pinned Visa route and locator format" do
    actor = Operator.create!(status_id: OperatorStatus::ACTIVE, security_mode_id: SecurityModeConfigurable::NORMAL)
    host = Rails.configuration.x.boot_config.fetch(:hosts).visa_staff.host
    origin = Oidc::AcmeServiceOrigin.from_configured_host(host, default_scheme: "https")
    completion = committed_completion(:org, actor, issuer: origin.origin)
    client = BaseFapiVisaClient.new(origin:, realm: :org)
    path = "/sign/in/session_delivery?reference=#{"A" * 43}"
    calls = []
    decision = { "outcome" => "committed", "delivery" => path }
    report =
      ->(**arguments) {
        calls << arguments.except(:sender)
        decision
      }

    BaseFapiVisaClient.stub(:new, client) do
      client.stub(:report_reservation_disposition, report) do
        result = BaseSignInDispositionOperation.call(realm: :org, completion:)

        assert_equal "committed", result.outcome
        assert_equal "#{origin.origin}#{path}", result.delivery_url
        assert_equal(
          { reservation: completion.reservation_public_id,
            completion: completion.public_id,
            base_outcome: "committed",
            receipt: completion.public_id, }, calls.first,
        )

        decision.delete("delivery")

        assert_nil BaseSignInDispositionOperation.call(realm: :org, completion:).delivery_url

        ["https://external.example.test#{path}", "//external.example.test#{path}",
         "#{path}&return_target=/dashboard", path.chop, "#{path}A", "", nil,].each do |invalid|
          decision["delivery"] = invalid
          assert_raises(BaseFapiVisaClient::ExchangeFailed) do
            BaseSignInDispositionOperation.call(realm: :org, completion:)
          end
        end
      end
    end
  end

  private

  def register_client(browser_reference:)
    ClientRegistrationCompletionMethod.find_or_create_by!(id: 1, key: "email")
    ClientRegistrationStatus::IDS.each { |id| ClientRegistrationStatus.find_or_create_by!(id:) }
    ClientEmailStatus.ensure_defaults!
    claims = {
      "mth" => "email",
      "idf" => "phase-two-#{SecureRandom.hex(8)}@example.test",
      "bdt" => "1990-01-01",
      "exp" => ClientRegistration.database_now.to_i + 120,
      "jti" => SecureRandom.uuid,
      "cer" => SecureRandom.urlsafe_base64(32),
    }
    result = ClientRegistrationStartCommitter.call!(
      claims:, browser_secret_digest: nil, new_browser_secret_digest: SecureRandom.hex(32),
      experience_reference: browser_reference, experience_host: APP_HOST,
    )
    Client.find(result.completion.client_id)
  end

  def store_browser_values(realm, host, explicit_values)
    model = (realm == :app) ? AppBrowserExperience : OrgBrowserExperience
    writer = BrowserPreferenceReferenceWriter.new(model:, host:, reference: nil)
    writer.save!(ttl: 1.day) { { explicit_values: } }.reference
  end

  def stored_browser_values(model, host, reference)
    model.find_by!(host:, reference_digest: Digest::SHA256.digest(reference)).explicit_values
  end

  def committed_completion(realm, actor, issuer: "https://visa.example.test")
    cell = RpCellBinding.fetch("rp_base_#{realm}")
    attempt_model = RpLoginAttemptPersistence.model_for(realm)
    now = attempt_model.database_now
    attempt = attempt_model.create!(
      handle_digest: SecureRandom.random_bytes(32), state_digest: SecureRandom.random_bytes(32),
      client_id: cell.client_id, issuer:, nonce: "nonce", verifier: "verifier",
      sender_key_version: "active", dpop_jkt: "dpop", return_path: "/dashboard", status: "exchanging",
      created_at: now, expires_at: now + 30.minutes,
    )
    writer = BaseSignInCompletionWriter.new(realm:)
    completion = writer.create!(
      attempt:, reservation_public_id: PublicId.generate, subject_ref: actor.public_id,
      browser_reference_digest: SecureRandom.random_bytes(32), deadline_at: attempt.expires_at,
      review_required: false,
    )
    tuple = (realm == :app) ? %w(avatar persona organization unit) : %w(agent bureau unit)
    staged = writer.stage_selection!(completion:, revision: completion.revision, selection: tuple)
    activating = writer.begin_activation!(completion: staged, revision: staged.revision)
    writer.commit!(completion: activating, revision: activating.revision) do
      seed_rp_cell_session(
        cell:, issuer:, subject: actor.public_id, sid: SecureRandom.uuid, absolute_expires_at: now + 1.hour,
      )
    end
    completion.reload
  end
end

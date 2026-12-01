# frozen_string_literal: true

require "test_helper"
require_relative "../support/rp_cell_session_helper"

class BaseSignInCompletionWriterTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include RpCellSessionHelper

  self.fixture_table_names = []

  test "App review stages exact offered values and refuses stale submissions" do
    writer = BaseSignInCompletionWriter.new(realm: :app)
    attempt = login_attempt(RpLoginAttempt)
    offered = { "theme" => { "account" => "system", "browser" => "dark" } }
    completion = create_completion(writer, attempt, offered_review: offered)

    assert_equal "review", completion.state
    assert_equal offered, completion.staging.review_values

    submitted = { "theme" => offered.fetch("theme").merge("decision" => "adopt") }
    changed = writer.stage_review!(completion:, revision: 0, review_values: submitted)

    assert_equal "selection", changed.state
    assert_equal 1, changed.revision
    assert_equal submitted, changed.staging.review_values
    assert_raises(BaseSignInCompletionWriter::InvalidTransition) do
      writer.stage_review!(completion:, revision: 0, review_values: {})
    end
    stored = BaseSignInCompletion.preload(:staging).find(completion.id)

    assert_equal submitted, stored.staging.review_values
  end

  test "Org skips empty review and rejects App avatar tuples" do
    writer = BaseSignInCompletionWriter.new(realm: :org)
    completion = create_completion(writer, login_attempt(RpBaseOrgLoginAttempt))

    assert_equal "selection", completion.state
    assert_empty completion.staging.review_values
    assert_raises(ArgumentError) do
      writer.stage_selection!(completion:, revision: 0, selection: %w(avatar persona organization unit))
    end
    assert_equal 0, completion.reload.revision

    staged = writer.stage_selection!(completion:, revision: 0, selection: %w(agent bureau unit))
    activating = writer.begin_activation!(completion: staged, revision: staged.revision)

    assert_equal %w(agent bureau unit), activating.staging.selection
    assert_equal "activating", activating.state
    assert_equal activating.id, writer.begin_activation!(completion:, revision: staged.revision).id
    assert_raises(BaseSignInCompletionWriter::InvalidTransition) do
      writer.cancel!(completion:, visa_cancelled: false)
    end
    cancelled = writer.cancel!(completion:, visa_cancelled: true)

    assert_equal "cancelled", cancelled.state
    assert_equal "cancelled", cancelled.login_attempt.status
    assert_nil cancelled.staging
    assert_nil cancelled.receipt
  end

  test "pending advances are refused at deadline and repeated expiry retains terminal evidence" do
    writer = BaseSignInCompletionWriter.new(realm: :app)
    attempt = login_attempt(RpLoginAttempt)
    completion = create_completion(writer, attempt)
    deadline = completion.deadline_at
    tick = Rational(1, 1_000_000)

    BaseSignInCompletion.stub(:database_now, deadline - tick) do
      staged = writer.stage_selection!(completion:, revision: 0, selection: %w(avatar persona corporation unit))

      assert_equal 1, staged.revision
    end

    BaseSignInCompletion.stub(:database_now, deadline) do
      assert_raises(BaseSignInCompletionWriter::InvalidTransition) do
        writer.begin_activation!(completion:, revision: 1)
      end
      expired = RpLoginAttempt.stub(:database_now, deadline) { writer.expire!(completion:) }

      assert_equal "expired", expired.state
      assert_nil expired.staging
      assert_nil expired.receipt
    end

    BaseSignInCompletion.stub(:database_now, deadline + tick) do
      expired = writer.expire!(completion:)

      assert_equal 2, expired.revision
      assert_equal "expired", expired.state
      assert_equal deadline, expired.deadline_at
    end
  end

  test "the final deadline check rolls back an ordinary RP session written inside completion" do
    realm = :app
    writer = BaseSignInCompletionWriter.new(realm:)
    attempt = login_attempt(RpLoginAttempt)
    completion = create_completion(writer, attempt)
    staged = writer.stage_selection!(completion:, revision: 0, selection: %w(avatar persona corporation unit))
    active = writer.begin_activation!(completion: staged, revision: staged.revision)
    cell = RpCellBinding.fetch("rp_base_app")
    deadline = active.deadline_at
    times = [deadline - Rational(1, 1_000_000), deadline]

    assert_no_difference -> { RpBaseAppSession.count } do
      BaseSignInCompletion.stub(:database_now, -> { times.shift }) do
        assert_raises(BaseSignInCompletionWriter::InvalidTransition) do
          writer.commit!(completion: active, revision: active.revision) do
            seed_rp_cell_session(
              cell:, issuer: attempt.issuer, subject: active.subject_ref, sid: PublicId.generate,
              absolute_expires_at: deadline + 1.hour,
            )
          end
        end
      end
    end

    assert_equal "activating", active.reload.state
    assert_not BaseSignInCompletionReceipt.exists?(completion_id: active.id)
  end

  test "repeated Solid Queue expiry reports the same durable closure reference" do
    writer = BaseSignInCompletionWriter.new(realm: :app)
    configured_host = Rails.configuration.x.boot_config.fetch(:hosts).visa_service.host
    origin = Oidc::AcmeServiceOrigin.from_configured_host(configured_host, default_scheme: "https")
    attempt = login_attempt(RpLoginAttempt, issuer: origin.origin)
    completion = create_completion(writer, attempt)
    calls = []
    visa_client = BaseFapiVisaClient.new(origin:, realm: :app)
    report =
      lambda do |**arguments|
        calls << arguments.except(:sender)
        { "outcome" => "expired" }
      end

    BaseSignInCompletion.stub(:database_now, completion.deadline_at) do
      assert_enqueued_with(
        job: BaseSignInCompletionDispositionJob, args: [{ realm: "app", completion_id: completion.id }],
      ) do
        BaseSignInCompletionExpiryJob.perform_now
      end

      RpLoginAttempt.stub(:database_now, completion.deadline_at) do
        BaseFapiVisaClient.stub(:new, visa_client) do
          visa_client.stub(:report_reservation_disposition, report) do
            2.times do
              BaseSignInCompletionDispositionJob.perform_now(realm: "app", completion_id: completion.id)
            end
          end
        end
      end
    end

    expected = { reservation: completion.reservation_public_id,
                 completion: completion.public_id,
                 base_outcome: "expired",
                 receipt: completion.public_id, }

    assert_equal [expected, expected], calls
    assert_equal "expired", completion.reload.state
    assert_equal 1, completion.revision
    assert_not BaseSignInCompletionReceipt.exists?(completion_id: completion.id)
  end

  private

  def login_attempt(model, issuer: "https://visa.example.test")
    now = model.database_now
    model.create!(
      handle_digest: SecureRandom.random_bytes(32), state_digest: SecureRandom.random_bytes(32),
      client_id: model::CLIENT_ID, issuer:, nonce: "nonce", verifier: "verifier",
      sender_key_version: "active", dpop_jkt: "dpop", return_path: "/dashboard", status: "exchanging",
      created_at: now, expires_at: now + 30.minutes,
    )
  end

  def create_completion(writer, attempt, offered_review: {})
    writer.create!(
      attempt:, reservation_public_id: PublicId.generate, subject_ref: PublicId.generate,
      browser_reference_digest: SecureRandom.random_bytes(32), deadline_at: attempt.expires_at,
      review_required: offered_review.present?, offered_review:,
    )
  end
end

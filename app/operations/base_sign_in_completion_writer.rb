# typed: false
# frozen_string_literal: true

# Owns the durable Base lifecycle. Writers acquire the RP attempt before the completion.
class BaseSignInCompletionWriter
  class InvalidTransition < StandardError; end

  CommitResult = Data.define(:rp_session, :review_values, :receipt)
  MODELS = {
    app: [RpBaseAppRecord, RpLoginAttempt, BaseSignInCompletion, RpBaseAppSession, BaseSignInStaging].freeze,
    org: [RpBaseOrgRecord, RpBaseOrgLoginAttempt, OrgBaseSignInCompletion, RpBaseOrgSession,
          OrgBaseSignInStaging,].freeze,
  }.freeze
  REVIEW_DECISIONS = %w(keep adopt).freeze
  TRANSITIONS = {
    "review" => %w(selection cancelled expired).freeze,
    "selection" => %w(activating cancelled expired).freeze,
    "activating" => %w(completed cancelled expired).freeze,
  }.freeze

  def self.model_for(realm) = MODELS.fetch(realm).fetch(2)
  public_class_method :model_for

  def initialize(realm:)
    @realm = realm
    @owner, @attempt_model, @model, @session_model, @staging_model = MODELS.fetch(realm)
  end

  public

  def create!(attempt:, reservation_public_id:, subject_ref:, browser_reference_digest:, deadline_at:,
              review_required:, offered_review: {})
    raise InvalidTransition, "incorrect login attempt owner" unless attempt.instance_of?(@attempt_model)

    check_review_values!(offered_review, offered: true)
    raise ArgumentError, "review admission must match offered values" unless review_required == offered_review.present?

    @attempt_model.with_slot(attempt.handle_digest) do
      locked_attempt = @attempt_model.lock.find(attempt.id)
      now = @model.database_now
      if locked_attempt.status != "exchanging" || deadline_at > locked_attempt.expires_at || deadline_at <= now
        raise InvalidTransition, "login attempt is not live for pending completion"
      end

      completion = @model.create!(
        public_id: PublicId.generate, login_attempt: locked_attempt, reservation_public_id:, subject_ref:,
        browser_reference_digest:, deadline_at:, state: (review_required ? "review" : "selection"),
      )
      @staging_model.create!(completion:, review_values: offered_review, selection: [])
      completion_records.find(completion.id)
    end
  end

  def stage_review!(completion:, revision:, review_values:)
    check_review_values!(review_values)
    with_locked(completion) do |locked, now|
      check_live!(locked, now:, revision:, state: "review")
      staging = locked.staging
      confirmed = review_values.transform_values { |item| item.except("decision") }
      unless confirmed.empty? || confirmed == staging.review_values
        raise InvalidTransition, "submitted review differs from the offered Experience values"
      end

      staging.update!(review_values:)
      transition!(locked, "selection")
    end
  end

  # The caller holds the verified account lock if the bootstrap can provision its graph.
  def provision_selection!(completion:, revision:)
    with_locked(completion) do |locked, now|
      check_live!(locked, now:, revision:, state: "selection")
      result = yield(locked)
      check_live!(locked, now: @model.database_now, revision:, state: "selection")
      result
    end
  end

  def stage_selection!(completion:, revision:, selection:)
    check_selection!(selection)
    with_locked(completion) do |locked, now|
      check_live!(locked, now:, revision:, state: "selection")
      locked.staging.update!(selection:)
      locked.update!(revision: locked.revision + 1)
      locked
    end
  end

  def begin_activation!(completion:, revision:)
    with_locked(completion) do |locked, now|
      check_live!(locked, now:)
      if locked.state == "activating" && [locked.revision, locked.revision - 1].include?(revision)
        next locked
      end

      check_live!(locked, now:, revision:, state: "selection")
      check_selection!(locked.staging.selection)
      transition!(locked, "activating")
    end
  end

  def commit!(completion:, revision:)
    with_locked(completion) do |locked, now|
      check_live!(locked, now:, revision:, state: "activating")
      staging = locked.staging
      check_selection!(staging.selection)
      review_values = staging.review_values
      session = yield(locked, staging)
      raise InvalidTransition, "local issuance must return a realm-local session" unless
        session.instance_of?(@session_model) && session.persisted?

      committed_at = @model.database_now
      raise InvalidTransition, "local issuance missed the pending deadline" if committed_at >= locked.deadline_at

      receipt = locked.create_receipt!(rp_session: session, committed_at:)
      clear_staging!(locked)
      transition!(locked, "completed")
      CommitResult.new(rp_session: session, review_values:, receipt:)
    end
  end

  def cancel!(completion:, visa_cancelled:)
    raise InvalidTransition, "Visa cancellation must be confirmed" unless visa_cancelled == true

    with_locked(completion) do |locked, now|
      next locked if locked.terminal?

      close_login_attempt!(locked, now:)
      clear_staging!(locked)
      transition!(locked, "cancelled")
    end
  end

  def expire!(completion:)
    with_locked(completion) do |locked, now|
      next locked if locked.terminal? || locked.deadline_at > now

      close_login_attempt!(locked, now:)
      clear_staging!(locked)
      transition!(locked, "expired")
    end
  end

  private

  def with_locked(completion)
    raise InvalidTransition, "incorrect completion owner" unless completion.instance_of?(@model)

    @owner.connected_to(role: :writing) do
      attempt = @attempt_model.find(completion.login_attempt_id)
      @attempt_model.with_slot(attempt.handle_digest) do
        @attempt_model.lock.find(attempt.id)
        locked = completion_records.lock.find(completion.id)
        yield locked, @model.database_now
      end
    end
  end

  def completion_records = @model.preload(:login_attempt, :staging, :receipt)

  def check_live!(completion, now:, revision: completion.revision, state: completion.state)
    unless completion.live?(now:) && completion.login_attempt.status == "exchanging" &&
        revision.is_a?(Integer) && completion.revision == revision && completion.state == state
      raise InvalidTransition, "completion state, revision, or deadline refused"
    end
  end

  def transition!(completion, target)
    unless TRANSITIONS.fetch(completion.state, []).include?(target)
      raise InvalidTransition, "completion transition is not allowed"
    end

    completion.update!(state: target, revision: completion.revision + 1)
    completion_records.find(completion.id)
  end

  def close_login_attempt!(completion, now:)
    attempt = completion.login_attempt
    return unless attempt.status.in?(RpLoginAttemptPersistence::ACTIVE_STATUSES)

    target = (attempt.expires_at <= now) ? "expired" : "cancelled"
    raise InvalidTransition, "pending login attempt could not be closed" unless attempt.transition_locked!(target)
  end

  def clear_staging!(completion)
    staging = completion.staging
    raise InvalidTransition, "pending completion is missing staged state" unless staging

    staging.destroy!
  end

  def check_review_values!(values, offered: false)
    keys = offered ? %w(account browser) : %w(account browser decision)
    valid = values.is_a?(Hash) && values.all? do |field, item|
      options = BaseExperienceResolver::OPTIONS[field]
      options && item.is_a?(Hash) && item.keys.sort == keys &&
        options.include?(item["account"]) && options.include?(item["browser"]) &&
        item["account"] != item["browser"] && (offered || REVIEW_DECISIONS.include?(item["decision"]))
    end
    raise ArgumentError, "invalid reviewed Experience values" unless valid
  end

  def check_selection!(selection)
    expected_size = (@realm == :app) ? 4 : 3
    return if selection.is_a?(Array) && selection.size == expected_size &&
      selection.all? { |part| part.is_a?(String) && part.present? }

    raise ArgumentError, "invalid initial Selector tuple"
  end
end

# typed: false
# frozen_string_literal: true

# Reads only explicit values. Account effects happen after the RP transaction commits.
class BaseSignInExperienceCommitter
  MODELS = {
    app: [Client, AppZenithRecord, AppAccountExperience, AppSettingRecord, AppBrowserExperience].freeze,
    org: [Operator, OrgZenithRecord, OrgAccountExperience, OrgSettingRecord, OrgBrowserExperience].freeze,
  }.freeze

  def self.review_differences(realm:, actor:, browser_reference:, host:)
    new(realm:, actor:, browser_reference:, host:).review_differences
  end

  def self.call(realm:, actor:, review_values:, browser_reference:, host:, completion:)
    new(realm:, actor:, browser_reference:, host:).call(review_values:, completion:)
  end

  public_class_method :review_differences, :call

  def initialize(realm:, actor:, browser_reference:, host:)
    @realm = realm
    actor_model, @account_owner, @account_model, @setting_owner, @browser_model = MODELS.fetch(realm)
    raise ArgumentError, "incorrect Experience actor owner" unless actor.instance_of?(actor_model)

    @actor = actor
    @reference = browser_reference
    @host = host
  end

  public

  def review_differences
    browser = browser_values
    account =
      @account_owner.connected_to(role: :writing) do
        @account_model.find_by(actor_id: @actor.id)&.explicit_values || {}
      end

    (browser.keys & account.keys).each_with_object({}) do |field, differences|
      next if account.fetch(field) == browser.fetch(field)

      differences[field] = { "account" => account.fetch(field), "browser" => browser.fetch(field) }
    end
  end

  def call(review_values:, completion:)
    check_committed_completion!(completion)
    browser = browser_values

    @account_owner.connected_to(role: :writing) do
      @actor.with_lock do
        record = @account_model.lock.find_by(actor_id: @actor.id)
        initialization = initialize_registration(record, completion, browser) if @realm == :app
        next initialization if initialization

        apply_review(record, review_values, browser)
      end
    end
  end

  private

  def check_committed_completion!(completion)
    model = BaseSignInCompletionWriter.model_for(@realm)
    unless completion.instance_of?(model)
      raise ArgumentError, "Experience application requires the realm-local Base completion"
    end

    model.connection_class_for_self.connected_to(role: :writing) do
      return if model.joins(:receipt).exists?(id: completion.id, subject_ref: @actor.public_id, state: "completed")
    end
    raise ArgumentError, "Experience application requires a committed Base completion"
  end

  def browser_values
    return {} unless @reference.is_a?(String) && /\A[A-Za-z0-9_-]{43}\z/.match?(@reference)

    @setting_owner.connected_to(role: :writing) do
      @browser_model.active_reference(
        host: @host, reference_digest: Digest::SHA256.digest(@reference),
        now: @browser_model.database_now,
      ).sole.explicit_values
    end
  rescue ActiveRecord::RecordNotFound
    {}
  end

  def initialize_registration(record, completion, browser)
    registration = ClientRegistrationCompletion.find_by(client_id: @actor.id)
    return unless registration
    return if AppAccountExperienceInitialization.exists?(actor_id: @actor.id)
    return unless first_sign_in_after_registration?(completion, registration)

    if record || browser.empty? || !original_browser?(registration)
      record_initialization!(registration, "skipped")
      return if record

      return :skipped
    end

    @account_model.create!(actor_id: @actor.id, explicit_values: browser)
    record_initialization!(registration, "applied")
    :applied
  end

  def first_sign_in_after_registration?(completion, registration)
    RpBaseAppRecord.connected_to(role: :writing) do
      first = BaseSignInCompletion.joins(:receipt)
        .where(subject_ref: @actor.public_id, state: "completed")
        .where(base_sign_in_completion_receipts: { committed_at: registration.completed_at.. })
        .order("base_sign_in_completion_receipts.committed_at ASC", :id)
        .pick(:id)
      first == completion.id
    end
  end

  def original_browser?(registration)
    return false unless @reference.is_a?(String)

    origin = ClientRegistrationExperienceOrigin.joins(:registration).find_by(
      client_registrations: { public_id: registration.sign_up_flow_ref },
    )
    origin && origin.host == @host && ActiveSupport::SecurityUtils.secure_compare(
      origin.experience_reference_digest, Digest::SHA256.digest(@reference),
    )
  end

  def record_initialization!(registration, disposition)
    AppAccountExperienceInitialization.create!(
      registration_completion: registration, actor: @actor, disposition:, recorded_at: @account_model.database_now,
    )
  end

  def apply_review(record, review_values, browser)
    changes = review_values.select { |_, item| item.fetch("decision") == "adopt" }
    return :unchanged if changes.empty?
    return :conflict unless record

    account = record.explicit_values
    return :conflict if changes.any? do |field, item|
      account[field] != item.fetch("account") || browser[field] != item.fetch("browser")
    end

    record.update!(explicit_values: account.merge(changes.transform_values { |item| item.fetch("browser") }))
    :applied
  end
end

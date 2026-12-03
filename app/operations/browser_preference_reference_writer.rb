# typed: false
# frozen_string_literal: true

class BrowserPreferenceReferenceWriter
  Result = Data.define(:record, :reference)
  class InvalidReference < StandardError; end

  def initialize(model:, host:, reference:)
    @model = model
    @host = host
    @reference = reference
  end

  public

  def read
    return if @reference.blank?

    on_writer { active_reference.first }
  end

  def save!(ttl:, retain_history: false)
    on_writer do
      @model.transaction do
        record = locked_reference
        if record && !retain_history
          record.update!(yield(record))
          Result.new(record:, reference: @reference)
        else
          record&.update!(state: "invalidated")
          create_record(ttl, yield(record))
        end
      end
    end
  end

  def reset!
    return if @reference.blank?

    on_writer do
      @model.transaction do
        active_reference.lock.first&.update!(state: "invalidated")
      end
    end
  end

  private

  def locked_reference
    return if @reference.blank?

    record = active_reference.lock.first
    raise InvalidReference unless record && record.expires_at > Time.current

    record
  end

  def create_record(ttl, attributes)
    reference = SecureRandom.urlsafe_base64(32, false)
    record = @model.create!(
      attributes.merge(
        host: @host, reference_digest: Digest::SHA256.digest(reference), expires_at: Time.current + ttl,
        state: "active",
      ),
    )
    Result.new(record:, reference:)
  end

  def active_reference
    @model.active_reference(host: @host, reference_digest: Digest::SHA256.digest(@reference))
  end

  def on_writer(&)
    @model.connection_class_for_self.connected_to(role: :writing, &)
  end
end

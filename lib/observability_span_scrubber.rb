# frozen_string_literal: true

require_relative "observability_redactor"

module ObservabilitySpanScrubber
  module_function

  SENSITIVE_ATTRIBUTE_KEYS = %w(
    http.url http.target http.route http.request.body http.request.method
    http.request.header.authorization http.request.header.cookie
    http.response.header.set_cookie
    url uri request_uri original_url query_string
    url.full url.query db.statement db.query.text enduser.id
    exception.message exception.stacktrace
    authorization cookie set_cookie token access_token id_token refresh_token
  ).freeze

  def scrub(span)
    attributes = span.attributes
    if attributes.is_a?(Hash)
      attributes.each do |key, value|
        scrub_attribute_in_place(key, value)
      end
    end

    span.events&.each do |event|
      next unless event.attributes.is_a?(Hash)

      event.attributes.each do |key, value|
        scrub_attribute_in_place(key, value)
      end
    end

    span
  end

  def scrub_span_data(span_data)
    scrubbed = span_data.dup
    attributes = span_data.attributes
    scrubbed.attributes = scrub_attribute_hash(attributes) if attributes.is_a?(Hash)
    events = span_data.events
    if events.is_a?(Array)
      scrubbed.events =
        events.map do |event|
          sanitized_event = event.dup
          sanitized_event.attributes = scrub_attribute_hash(event.attributes) if event.attributes.is_a?(Hash)
          sanitized_event
        end
    end
    scrubbed
  end

  def scrub_attribute(key, value)
    return ObservabilityRedactor::REDACTED if sensitive_attribute_key?(key)

    case value
    when Hash, Array, String
      ObservabilityRedactor.scrub(value)
    else
      value
    end
  end

  def sensitive_attribute_key?(key)
    normalized = key.to_s.tr("-", "_").downcase
    return true if SENSITIVE_ATTRIBUTE_KEYS.include?(normalized)
    return true if normalized.start_with?("email.") && normalized != "email.x_mailer"
    return true if normalized == "args" || normalized.end_with?(".args")

    normalized.include?("authorization") || normalized.include?("cookie")
  end

  def scrub_attribute_hash(attributes)
    attributes.each_with_object({}) do |(key, value), result|
      result[key] = scrub_attribute(key, value)
    end
  end

  def scrub_attribute_in_place(key, value)
    sanitized = scrub_attribute(key, value)
    return if sanitized == value

    case value
    when String
      value.replace(sanitized) unless value.frozen?
    when Array
      value.replace(sanitized.is_a?(Array) ? sanitized : [sanitized]) unless value.frozen?
    when Hash
      if sensitive_attribute_key?(key)
        value.transform_values! { ObservabilityRedactor::REDACTED } unless value.frozen?
      else
        value.replace(sanitized) unless value.frozen?
      end
    end
  end

  public_class_method :scrub_span_data

  class Processor
    public

    def initialize(delegate)
      @delegate = delegate
    end

    def on_start(span, parent_context)
      @delegate.on_start(span, parent_context)
    end

    def on_finishing(span)
      # The SDK holds the span mutex here and exposes a frozen attributes hash, so scrub mutable
      # values in place; the exporter wrapper handles values that cannot be changed in this hook.
      ObservabilitySpanScrubber.scrub(span)
    end

    def on_finish(span)
      @delegate.on_finish(span)
    end

    def force_flush(timeout: nil)
      @delegate.force_flush(timeout:)
    end

    def shutdown(timeout: nil)
      @delegate.shutdown(timeout:)
    end
  end

  class ScrubbingExporter
    public

    def initialize(delegate)
      @delegate = delegate
    end

    def export(span_data, timeout: nil)
      # Scrub a copied SpanData at the final boundary without reaching into SDK-owned internals.
      scrubbed = span_data.map { |item| ObservabilitySpanScrubber.scrub_span_data(item) }
      @delegate.export(scrubbed, timeout:)
    end

    def force_flush(timeout: nil)
      @delegate.force_flush(timeout:)
    end

    def shutdown(timeout: nil)
      @delegate.shutdown(timeout:)
    end
  end

  private_class_method :scrub_attribute, :sensitive_attribute_key?, :scrub_attribute_hash,
                       :scrub_attribute_in_place
end

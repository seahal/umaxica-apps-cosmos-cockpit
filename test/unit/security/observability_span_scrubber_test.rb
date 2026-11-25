# typed: false
# frozen_string_literal: true

require "test_helper"
require "opentelemetry/sdk"
require "opentelemetry/sdk/trace/export/in_memory_span_exporter"
# require "helpers/global_test_support"

class ObservabilitySpanScrubberTest < ActiveSupport::TestCase
  self.fixture_table_names = []

  class MutableSpan
    attr_reader :attributes, :events

    def initialize(attributes, events: [])
      @attributes = attributes
      @events = events
    end
  end

  test "scrub returns the span unchanged when attributes are not a hash" do
    span = MutableSpan.new(nil)

    assert_same span, ObservabilitySpanScrubber.scrub(span)
  end

  test "scrub updates attributes through the span interface" do
    span = MutableSpan.new({ "authorization" => "secret".dup })

    _ = ObservabilitySpanScrubber.scrub(span)

    assert_equal ObservabilityRedactor::REDACTED, span.attributes["authorization"]
  end

  test "scrub preserves scalar attributes that do not contain sensitive data" do
    span = MutableSpan.new({ "request.count" => 42 })

    _ = ObservabilitySpanScrubber.scrub(span)

    assert_equal 42, span.attributes["request.count"]
  end

  test "scrub_attribute scrubs nested sensitive values under a non-sensitive key" do
    span = MutableSpan.new({ "details" => "https://example.com/path?jwt=secret".dup })

    _ = ObservabilitySpanScrubber.scrub(span)

    assert_equal "https://example.com/path", span.attributes["details"]
  end

  test "scrub_attribute scrubs Hash and Array values under a non-sensitive key" do
    span = MutableSpan.new(
      {
        "payload" => { "token" => "secret".dup },
        "entries" => ["https://example.com/x?code=abc".dup],
      },
    )

    _ = ObservabilitySpanScrubber.scrub(span)

    assert_equal ObservabilityRedactor::REDACTED, span.attributes["payload"]["token"]
    assert_equal "https://example.com/x", span.attributes["entries"].first
  end

  test "scrub redacts full-url attribute keys without delegating to URL parsing" do
    span = MutableSpan.new({ "http.url" => "https://app.example.com/callback?code=abc&state=xyz".dup })

    _ = ObservabilitySpanScrubber.scrub(span)

    assert_equal ObservabilityRedactor::REDACTED, span.attributes["http.url"]
  end

  test "scrub redacts token-family attribute keys outright" do
    span = MutableSpan.new(
      {
        "token" => "t".dup,
        "access_token" => "at".dup,
        "id_token" => "it".dup,
        "refresh_token" => "rt".dup,
      },
    )

    _ = ObservabilitySpanScrubber.scrub(span)

    span.attributes.each_value { |value| assert_equal ObservabilityRedactor::REDACTED, value }
  end

  test "sensitive_attribute_key? matches authorization and cookie substrings" do
    span = MutableSpan.new(
      {
        "x-custom-authorization" => "secret".dup,
        "my-cookie-value" => "y".dup,
      },
    )

    _ = ObservabilitySpanScrubber.scrub(span)

    assert_equal ObservabilityRedactor::REDACTED, span.attributes["x-custom-authorization"]
    assert_equal ObservabilityRedactor::REDACTED, span.attributes["my-cookie-value"]
  end

  test "scrub redacts ActionMailer attributes that must not reach a trace" do
    span = MutableSpan.new(
      {
        "email.subject" => "Your one-time verification code is 123456".dup,
        "email.to.address" => "person@example.com".dup,
        "email.body" => "Your code is 123456".dup,
        "args" => [{ "otp_code" => "123456".dup }],
      },
    )

    _ = ObservabilitySpanScrubber.scrub(span)

    assert_equal ObservabilityRedactor::REDACTED, span.attributes["email.subject"]
    assert_equal ObservabilityRedactor::REDACTED, span.attributes["email.to.address"]
    assert_equal ObservabilityRedactor::REDACTED, span.attributes["email.body"]
    assert_equal [ObservabilityRedactor::REDACTED], span.attributes["args"]
  end

  test "scrub preserves the explicitly allowed ActionMailer mailer attribute" do
    span = MutableSpan.new({ "email.x_mailer" => "Email::App::OtpMailer" })

    _ = ObservabilitySpanScrubber.scrub(span)

    assert_equal "Email::App::OtpMailer", span.attributes["email.x_mailer"]
  end

  test "scrub redacts exception event attributes even when span attributes are absent" do
    event = Struct.new(:attributes).new(
      {
        "exception.message" => "telephone=5551234".dup,
        "exception.stacktrace" => "credential_id=credential-reference".dup,
      },
    )
    span = MutableSpan.new(nil, events: [event])

    _ = ObservabilitySpanScrubber.scrub(span)

    assert_equal ObservabilityRedactor::REDACTED, event.attributes["exception.message"]
    assert_equal ObservabilityRedactor::REDACTED, event.attributes["exception.stacktrace"]
  end

  test "processor scrubs mutable attributes and event values on finishing" do
    exception_event = Struct.new(:attributes).new(
      { "exception.message" => "telephone=5551234".dup },
    )
    span = MutableSpan.new(
      { "db.statement" => "SELECT * FROM clients".dup },
      events: [exception_event],
    )
    processor = ObservabilitySpanScrubber::Processor.new(nil)

    processor.on_finishing(span)

    assert_equal ObservabilityRedactor::REDACTED, span.attributes.fetch("db.statement")
    assert_equal ObservabilityRedactor::REDACTED, exception_event.attributes.fetch("exception.message")
  end

  test "scrubbed spans reach the batch exporter after on_finishing" do
    exporter = OpenTelemetry::SDK::Trace::Export::InMemorySpanExporter.new
    scrubbing_exporter = ObservabilitySpanScrubber::ScrubbingExporter.new(exporter)
    batch_processor = OpenTelemetry::SDK::Trace::Export::BatchSpanProcessor.new(
      scrubbing_exporter,
      schedule_delay: 60_000,
      max_queue_size: 8,
      max_export_batch_size: 8,
      start_thread_on_boot: false,
    )
    processor = ObservabilitySpanScrubber::Processor.new(batch_processor)
    provider = OpenTelemetry::SDK::Trace::TracerProvider.new
    provider.add_span_processor(processor)
    span = provider.tracer("observability-span-scrubber-test").start_span("database query")
    span.set_attribute("url.full", "https://example.com/people?token=secret".freeze)
    span.set_attribute("url.query", "?token=secret")
    span.set_attribute("db.statement", "SELECT * FROM clients WHERE email='person@example.com'")
    span.set_attribute("db.query.text", "SELECT * FROM clients WHERE email='person@example.com'")
    span.set_attribute("enduser.id", "client-reference")
    span.record_exception(StandardError.new("telephone=5551234"))

    span.finish

    assert_equal OpenTelemetry::SDK::Trace::Export::SUCCESS, processor.force_flush(timeout: 5)

    exported_span = exporter.finished_spans.fetch(0)
    exception_event = exported_span.events.find { |event| event.name == "exception" }

    assert_equal ObservabilityRedactor::REDACTED, exported_span.attributes.fetch("url.full")
    assert_equal ObservabilityRedactor::REDACTED, exported_span.attributes.fetch("url.query")
    assert_equal ObservabilityRedactor::REDACTED, exported_span.attributes.fetch("db.statement")
    assert_equal ObservabilityRedactor::REDACTED, exported_span.attributes.fetch("db.query.text")
    assert_equal ObservabilityRedactor::REDACTED, exported_span.attributes.fetch("enduser.id")
    assert_equal ObservabilityRedactor::REDACTED, exception_event.attributes.fetch("exception.message")
    assert_equal ObservabilityRedactor::REDACTED, exception_event.attributes.fetch("exception.stacktrace")
  end
end

# frozen_string_literal: true

require "test_helper"
# require "helpers/global_test_support"

class SentryInitializerTest < ActiveSupport::TestCase
  self.fixture_table_names = []

  test "configures pii off and scrubs sensitive event data" do
    assert_not Sentry.configuration.send_default_pii
    assert Sentry.configuration.before_send
  end

  test "before_send scrubs request fields and nested event data" do
    request = Struct.new(:url, :query_string, :env, :data, :headers, :cookies).new(
      "https://example.com/path?token=secret",
      "token=secret",
      {
        "HTTP_AUTHORIZATION" => "Bearer secret",
        "HTTP_COOKIE" => "session=secret",
      },
      {
        params: [{ access_token: "secret" }],
      },
      {
        authorization: "Bearer secret",
        cookie: "session=secret",
      },
      {
        session_id: "secret",
      },
    )
    breadcrumb = Struct.new(:message, :data).new("https://example.com/path?code=abc", { token: "secret" })
    frame = Struct.new(:vars).new({ telephone: "5551234" })
    stacktrace = Struct.new(:frames).new([frame])
    exception_value = Struct.new(:value, :stacktrace).new("failure jwk: private-key", stacktrace)
    exception = Struct.new(:values).new([exception_value])
    event = Struct.new(
      :request, :extra, :tags, :user, :breadcrumbs, :exception, :message, :logentry, :contexts, :transaction,
    ).new(
      request,
      { original_url: "https://example.com/path?code=abc" },
      { token: "secret" },
      { email: "person@example.com" },
      [breadcrumb],
      exception,
      "failure token=secret-value",
      { message: "recovery_code=secret" },
      { birthdate: "2000-01-01" },
      "request_id=request-reference",
    )

    scrubbed = Sentry.configuration.before_send.call(event, nil)

    assert_equal "https://example.com/path", scrubbed.request.url
    assert_equal "[FILTERED]", scrubbed.request.query_string
    assert_equal "[FILTERED]", scrubbed.request.env["HTTP_AUTHORIZATION"]
    assert_equal "[FILTERED]", scrubbed.request.headers[:authorization]
    assert_equal "[FILTERED]", scrubbed.request.cookies[:session_id]
    assert_equal "[FILTERED]", scrubbed.request.data.dig(:params, 0, :access_token)
    assert_equal "https://example.com/path", scrubbed.extra[:original_url]
    assert_equal "[FILTERED]", scrubbed.tags[:token]
    assert_equal "[FILTERED]", scrubbed.user[:email]
    assert_equal "https://example.com/path", scrubbed.breadcrumbs.first.message
    assert_equal "[FILTERED]", scrubbed.breadcrumbs.first.data[:token]
    assert_equal "failure jwk: [FILTERED]", scrubbed.exception.values.first.value
    assert_equal "[FILTERED]", scrubbed.exception.values.first.stacktrace.frames.first.vars[:telephone]
    assert_equal "failure [FILTERED]", scrubbed.message
    assert_equal "[FILTERED]", scrubbed.logentry[:message]
    assert_equal "[FILTERED]", scrubbed.contexts[:birthdate]
    assert_equal "request_id=[FILTERED]", scrubbed.transaction
  end

  test "before_send_transaction scrubs span data and transaction fields" do
    event = Struct.new(:message, :transaction, :contexts, :extra, :tags, :spans).new(
      "credential_id=credential-reference",
      "url=https://example.com/path?token=secret",
      { telephone: "5551234" },
      {},
      {},
      [{ data: { "db.statement" => "SELECT * FROM clients" } }],
    )

    scrubbed = Sentry.configuration.before_send_transaction.call(event, nil)

    assert_equal "credential_id=[FILTERED]", scrubbed.message
    assert_equal "url=[FILTERED]", scrubbed.transaction
    assert_equal "[FILTERED]", scrubbed.contexts[:telephone]
    assert_equal "[FILTERED]", scrubbed.spans.first.dig(:data, "db.statement")
  end

  test "scrubs Sentry log-entry bodies and attributes before send" do
    log_entry = Struct.new(:body, :template, :attributes).new(
      "telephone=5551234",
      "Verification failed",
      { "credential_id" => "credential-reference" },
    )

    scrubbed = Sentry.configuration.before_send_log.call(log_entry)

    assert_same log_entry, scrubbed
    assert_equal "telephone=[FILTERED]", scrubbed.body
    assert_equal "Verification failed", scrubbed.template
    assert_equal "[FILTERED]", scrubbed.attributes["credential_id"]
  end
end

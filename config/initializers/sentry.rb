# frozen_string_literal: true

require Rails.root.join("lib/observability_redactor").to_s

Sentry.init do |config|
  config.environment = Rails.env
  config.send_default_pii = false
  config.before_send =
    lambda do |event, _hint|
      if event.request
        event.request.url = ObservabilityRedactor.scrub(event.request.url) if event.request.url
        event.request.query_string = ObservabilityRedactor::REDACTED if event.request.query_string
        event.request.env = ObservabilityRedactor.scrub(event.request.env) if event.request.env
        event.request.data = ObservabilityRedactor.scrub(event.request.data) if event.request.data
        event.request.headers = ObservabilityRedactor.scrub(event.request.headers) if event.request.headers
        event.request.cookies = ObservabilityRedactor.scrub(event.request.cookies) if event.request.cookies
      end
      event.exception&.values&.each do |exception_value|
        exception_value.value = ObservabilityRedactor.scrub(exception_value.value) if exception_value.value
        exception_value.stacktrace&.frames&.each do |frame|
          frame.vars = ObservabilityRedactor.scrub(frame.vars) if frame.vars
        end
      end
      event.message = ObservabilityRedactor.scrub(event.message) if event.message
      if event.respond_to?(:logentry=)
        event.logentry = ObservabilityRedactor.scrub(event.logentry)
      end
      # sentry-ruby 7.2 represents error-event logentry text as `message`; log events use the
      # separate before_send_log callback below.
      event.transaction = ObservabilityRedactor.scrub(event.transaction) if event.transaction
      event.contexts = ObservabilityRedactor.scrub(event.contexts) if event.contexts
      event.extra = ObservabilityRedactor.scrub(event.extra) if event.extra
      event.tags = ObservabilityRedactor.scrub(event.tags) if event.tags
      event.user = ObservabilityRedactor.scrub(event.user) if event.user
      event.breadcrumbs&.each do |breadcrumb|
        breadcrumb.data = ObservabilityRedactor.scrub(breadcrumb.data) if breadcrumb.data
        breadcrumb.message = ObservabilityRedactor.scrub(breadcrumb.message) if breadcrumb.message.is_a?(String)
      end
      event
    end
  config.before_send_transaction =
    lambda do |event, _hint|
      event.message = ObservabilityRedactor.scrub(event.message) if event.message
      event.transaction = ObservabilityRedactor.scrub(event.transaction) if event.transaction
      event.contexts = ObservabilityRedactor.scrub(event.contexts) if event.contexts
      event.extra = ObservabilityRedactor.scrub(event.extra) if event.extra
      event.tags = ObservabilityRedactor.scrub(event.tags) if event.tags
      event.spans = ObservabilityRedactor.scrub(event.spans) if event.spans
      event
    end
  config.before_send_log =
    lambda do |log_entry|
      log_entry.body = ObservabilityRedactor.scrub(log_entry.body) if log_entry.body
      log_entry.template = ObservabilityRedactor.scrub(log_entry.template) if log_entry.template
      log_entry.attributes = ObservabilityRedactor.scrub(log_entry.attributes) if log_entry.attributes
      log_entry
    end
end

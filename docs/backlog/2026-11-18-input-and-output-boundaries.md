# Request input, private file delivery and diagnostic output

Deferred review notes for Governance at `29d72ed24acd70722f83a2f06ef61db0a4225276`, 2026-11-18. The
review followed request data through representative currently routed handlers and searched
first-party code for execution, rendering, query and file sinks. These observations describe the
traced paths.

## Database, browser and message rendering

- The APP group API selects name and description, passes them to Active Record as attributes and
  returns selected columns. The browser constructs the group link from a route helper and renders
  the name as React text. A JSONB validator that uses SQL binds the serialized value to a
  placeholder. The review found no request-driven SQL, NoSQL, search expression, Markdown, CSV or
  template execution in the paths traced. Blazer exposes SQL intentionally on its diagnostic host
  under its own development middleware and credentials.
  [Group parameters](../../app/controllers/base/app/api/v0/avatar/groups_controller.rb#L98) ·
  [Database write](../../app/services/group_management/create.rb#L38) ·
  [Route helper](../../app/controllers/base/app/groups_controller.rb#L25) ·
  [React rendering](../../src/pages/base/app/groups/index.tsx#L27) ·
  [JSONB predicate](../../app/validators/jsonb_text_uniqueness_validator.rb#L48) ·
  [Blazer middleware](../../config/initializers/blazer.rb#L23)
- The sink search covered process execution, evaluation, unsafe deserialization, dynamic function
  construction and raw DOM writes. Matches included development tools that launch a fixed command
  with argument separation, test-only DOM fixtures and a production JavaScript regular-expression
  match. The review found no external request path to those execution sinks.
  [Architecture measurement](../../lib/architecture_baseline.rb#L34) ·
  [JavaScript field-name parsing](../../src/features/org_admin/AdminConfirmation.tsx#L55)
- The promotional mail template uses ERB for the title and Rails' sanitizing `simple_format` helper
  for the body. The CTA parser accepts HTTPS with a host, rejects user information and control
  characters, and allows external HTTPS hosts. The unsubscribe header is assembled from a route
  helper, configured host and record-scoped token. No public Governance route directly connecting
  arbitrary recipient, subject and body to those mail adapters was established.
  [Mailer template](../../app/views/email/app/promotional_mailer/notice.html.erb) ·
  [CTA validation](../../app/mailers/concerns/safe_promotional_cta_url.rb#L9) ·
  [Unsubscribe headers](../../app/mailers/concerns/promotional_email_unsubscribe_headers.rb#L26) ·
  [Mail queue adapter](../../app/adapters/promotion_email_adapter.rb#L11)

## Outbound requests, redirects and files

- The Avatar and Membership clients derive their host from configuration and encode object
  references in fixed request paths. The common Faraday builder sets timeouts and omits automatic
  redirect following. It offers optional public-address validation and pins the resolved address
  when enabled. The traced configuration-owned callers use the ordinary adapter. No arbitrary
  user-selected host reaching localhost, an internal network or a metadata service was established.
  DNS, egress policy and actual connectivity remain deployment questions.
  [Avatar client](../../app/adapters/avatar_authority_client.rb#L29) ·
  [Membership client](../../app/adapters/membership_authority_client.rb#L14) ·
  [HTTP builder](../../app/lib/outbound_http/connection.rb#L28) ·
  [Optional address checks](../../app/lib/outbound_http/connection_adapter_port.rb#L31)
- Local return paths reject schemes, hosts, network-path references, backslashes and control
  characters. The cross-origin helper issues a signed Jump ticket and redirects to the configured
  gateway. The receiving service owns the final navigation policy. A signed ticket alone does not
  prove how a deployed gateway validates the destination.
  [Local path resolver](../../app/resolvers/redirects_path_target_resolver.rb#L21) ·
  [Cross-origin redirect](../../app/controllers/concerns/common_redirect.rb#L39) ·
  [Ticket destination validation](../../app/lib/jump_rt_issuer.rb#L79)
- The APP Avatar create/update API permits moniker and handle at creation and moniker at update. It
  exposes no image assignment through those attributes. For stored avatar attachments, Shrine uses
  Marcel, allows JPEG, PNG, WebP or GIF and caps the attachment at 5 MiB. The storage key derives
  from the owner and randomness without the supplied filename. Delivery authorizes the selected
  avatar and checks the MIME type before returning bytes. The local default image uses a fixed path.
  Bucket ACLs and direct-upload policies require separate deployment evidence.
  [Avatar parameters](../../app/controllers/base/app/api/v0/avatar/avatars_controller.rb#L54) ·
  [MIME analyzer](../../config/initializers/shrine.rb#L18) ·
  [Uploader limits](../../app/uploaders/avatar_image_uploader.rb#L4) ·
  [Key generation](../../app/uploaders/application_uploader.rb#L90) ·
  [Private delivery](../../app/controllers/base/app/api/v0/avatar/selected_images_controller.rb#L34)
  · [Fixed default path](../../app/controllers/base/app/dashboard_avatar_images_controller.rb#L13)

## Logs and telemetry

- Ordinary application events pass through a structured JSON formatter and redactor. Rails filters
  sensitive request parameters. The installed Lograge version removes the query string from its
  request path and redirect location, and the application also scrubs those fields. These controls
  cover the inspected log paths. Exception messages, upstream proxy logs, actual retention and
  downstream access require separate evidence. [Structured events](../../lib/jit_log_event.rb#L9) ·
  [Redactor](../../lib/observability_redactor.rb#L43) ·
  [Parameter filters](../../config/initializers/filter_parameter_logging.rb#L4) ·
  [Access log formatter](../../config/initializers/lograge.rb#L54)
- CSP intake bounds the request body at 64 KiB and declares a request-count limit. Each accepted
  report in a batch becomes a separate log event. The parser has no independent limit on accepted
  reports per request. This can increase log volume and processing time even while the request-count
  limit holds. A future decision could bound or aggregate report events and specify what to record
  when excess events are discarded.
  [Intake limits](../../app/controllers/concerns/csp_violation_report.rb#L19) ·
  [Batch processing](../../app/services/csp_violation_report_intake.rb#L70) ·
  [Subscriber](../../app/subscribers/csp_violation_subscriber.rb#L9)
- Sentry disables default PII and applies a pre-send scrubber to selected request and event fields.
  OpenTelemetry registers a span scrubber. In installed SDK 1.13.1,
  `Configurator#configure_span_processors` uses explicitly registered processors when present and
  installs environment-selected exporters only when the processor list is empty. The initializer
  alone supplies no evidence that unscrubbed spans reached a collector. Verify the effective
  processor/exporter chain and inspect synthetic redacted events if export is enabled in a
  deployment. [Sentry](../../config/initializers/sentry.rb#L5) ·
  [OpenTelemetry](../../config/initializers/opentelemetry.rb#L68) ·
  [Span scrubber](../../lib/observability_span_scrubber.rb#L16) ·
  [Logging contract](../security/observability-boundary.md)

Earlier review notes preserve additional file and redirect scenarios for future changes. This review
did not test the deployed ingress, storage, mail providers, diagnostic sinks or response timing.
[Earlier URL and upload review](../../plans/backlog/2026-10-22-url-path-upload-security-followups.md)
· [RP return-path exposure](2026-10-23-rp-target-link-uri-path-exposure.md)

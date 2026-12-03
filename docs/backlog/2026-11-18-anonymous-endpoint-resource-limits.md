# Anonymous health checks and CSP report volume

Status: Deferred for separate operations and telemetry decisions. Static review on 2026-11-18.

## Readiness checks

The public readiness and aggregate health handlers run the readiness profile on every request. Each
configured database class receives one `SELECT 1` on each of the writing and reading roles. With
healthy dependencies this gives ten queries per APP request, six per ORG or Tech request and two per
COM request. Liveness and startup check process state. The readiness implementation has a 0.2-second
timeout per database class and a one-second total deadline. The bare controller does not declare a
request rate or concurrency limit for health checks. These paths therefore consume application
workers and DB connections even when the caller has no login session.
[Readiness entry](../../app/controllers/base/app/health/readinesses_controller.rb#L17),
[JSON aggregate](../../app/controllers/base/app/api/v0/healths_controller.rb#L27),
[bare controller](../../app/controllers/base/app/bare_controller.rb#L8),
[database queries](../../app/services/health.rb#L155),
[profiles](../../app/services/health.rb#L219), [deadline](../../app/services/health.rb#L284),
[Tech profile](../../app/controllers/tech/org/health/readinesses_controller.rb#L11).

Determine which callers need dependency readiness and which need only liveness. Verify the
monitoring interval, edge access rules and connection-pool budget before choosing a protected
monitoring path, request cap or concurrency limit. Preserve the orchestrator's ability to obtain a
fresh readiness verdict. No saturation or public reachability was measured.

## CSP report intake

The four surfaces accept anonymous CSP reports. Each report controller declares 120 requests per
minute per remote IP and reads at most 64 KiB plus one byte to detect an oversized body. The intake
rejects bodies over 64 KiB. Each accepted batch entry emits its own event, which the subscriber
logs. The limits bound requests and bytes. Event count per request is indirectly bounded by body
size, with no separate report-count cap in the parser. A busy intake can therefore consume log
capacity even within the request limit. Account state and credentials are outside this endpoint's
purpose. [Controller limits](../../app/controllers/concerns/csp_violation_report.rb#L17),
[bounded read](../../app/controllers/concerns/csp_violation_report.rb#L59),
[batch processing](../../app/services/csp_violation_report_intake.rb#L70),
[subscriber](../../app/subscribers/csp_violation_subscriber.rb#L9).

Decide whether expected browser batch sizes and actual logging capacity justify a report-count limit
or aggregation policy. Check edge limits and telemetry retention with the deployment owner. The
review measured neither log growth nor downstream costs. The production boot guard also limits what
can be inferred about present deployment exposure.
[Telemetry boundary](../security/observability-boundary.md),
[boot guard](../../config/application.rb#L18).

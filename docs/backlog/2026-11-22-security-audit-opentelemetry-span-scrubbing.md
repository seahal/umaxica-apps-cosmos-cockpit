# OpenTelemetry span scrubbing suppresses OTLP export, mutates post-freeze, and misses events & modern attributes

Status: Span finishing, events, modern semantic-convention attributes, and scrubbed OTLP export tests pass in the 219-run focused suite (2026-11-24). Repository-wide verification remains open: the Rails suite was interrupted at 4,504 runs, 21,282 assertions, 34 failures, and 1,501 errors, mostly foreign-key fixture errors outside this focused set; RuboCop reports 59 repository offenses and direct Brakeman reports four weak `Unscoped Find` warnings.
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-18-development-ingress-and-diagnostics.md`](2026-11-18-development-ingress-and-diagnostics.md).

## Affected locations

- `config/initializers/opentelemetry.rb:90-107`
- `lib/observability_span_scrubber.rb:8-52`

## Observation

1. `config/initializers/opentelemetry.rb:90` calls `c.add_span_processor(...)` with only an
   anonymous scrubber class. In `OpenTelemetry::SDK::Configurator#configure_span_processors`,
   adding any span processor disables `wrapped_exporters_from_env`, suppressing OTLP export
   entirely (conversely, adding an exporter before it would export unscrubbed spans).
2. The processor implements `on_finish(span)` instead of `on_finishing(span)`. Because
   `Span#finish` freezes `@attributes` and `@events` before `on_finish`, the scrubber falls back
   to `instance_variable_set(:@attributes, ...)` post-freeze.
3. `ObservabilitySpanScrubber.scrub` never inspects `span.events` (such as `exception.message`
   from `span.record_exception`) and omits modern OpenTelemetry Semantic Conventions keys
   (`url.full`, `url.query`, `db.statement`, `db.query.text`, `enduser.id`).

## Recommended remediation

Register an ordered processor pipeline that scrubs in `on_finishing(span)` before freeze and
forwards to an explicit OTLP `BatchSpanProcessor`. Extend `ObservabilitySpanScrubber` to scrub
`span.events` and modern SemConv attributes, and configure instrumentation options (such as
`db_statement: :obfuscate` / `:omit`).

## 2026-11-23 implementation disposition

The scrubber now edits spans during `on_finishing`, including events and selected semantic
convention attributes, and the configured OTLP exporter receives scrubbed spans through the final
export boundary. A direct SDK export check and focused RuboCop passed. Rails Minitest execution is
blocked before tests run by the missing configured PostgreSQL socket.

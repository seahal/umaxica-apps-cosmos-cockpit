# Unredacted `Rails.logger.error` of PostgreSQL `RecordNotUnique` message and backtrace in `Operator`

Status: open (Medium finding from 2026-11-22 security audit).
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.

## Affected location

- `app/models/operator.rb:359-363`

## Observation

In `Operator#retry_on_public_id_collision`, when `ActiveRecord::RecordNotUnique` persists after
retries, lines 359-363 log raw `e.message` (which from PostgreSQL includes SQL statements and
failing key/column values) and `e.backtrace.first(5)` directly via `Rails.logger.error`, bypassing
`JitLogEvent.format` and `ObservabilityRedactor`.

## Recommended remediation

Log structured, redacted metadata via `JitLogEvent.format` (recording `error_class: e.class.name`
and non-sensitive identifiers) without raw `e.message` or raw backtraces.

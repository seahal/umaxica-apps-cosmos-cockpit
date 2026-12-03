# Execution Tasks

Ordered execution units for [the selected security audit remediations](spec.md).

## Batch 1 — Observability

- Implemented AC-1 and AC-2 in the shared redactor, Sentry callbacks, and OpenTelemetry exporter
  pipeline. The focused redactor, Sentry, span-finishing, event, semantic-convention, and SDK export
  tests pass in the 219-test regression run (2026-11-24).

## Batch 2 — Middleware, request limits, and API gates

- Implemented AC-3, AC-4, and AC-5. The development middleware stack now starts with
  `TrustedForwardedHeaders`; development and test middleware output both place it first. The
  focused header, Jump, FQDN, and rate-limit tests pass, including 119/120/121 requests and callback
  checks for all 26 owner APIs plus Tech (2026-11-24).
- Production middleware construction remains blocked because no production database provider is
  configured.

## Batch 3 — Authentication and logout

- Implemented AC-6 through AC-9 and updated the current security docs and lifecycle inventory.
  Focused lock/session, TOTP, secret-attempt, and Visa logout tests pass in the 219-test regression
  run (2026-11-24). Visa and Jump behavior was exercised with local service stubs; live Visa/Access
  and real-browser behavior remain unverified.
- AC-10 is implemented: the issuer places the active RP session's integer `id` in `rp_session_id`,
  while the browser cookie continues to use the 21-character `public_id`:

  Before: `{"rp_session_id":"<21-character public_id>"}`
  After: `{"rp_session_id":12345}`

  The issuer sources the integer from the validated writer row's authoritative `session.id`;
  `session.public_id` remains the browser cookie credential. The database declares `id` as `bigint`
  in both Base RP stores. The verifier rejects strings, non-integers, nonpositive values and
  signed-`bigint` overflow, then looks up the active session by `id` in the realm's writer. The
  browser cookie path remains unchanged: `OidcCallback` writes `session.public_id`, and
  `BaseRpSessionAuthenticator` still resolves that browser value by `public_id`; the existing
  callback integration test asserts this behavior. This keyed JWT claim has no tuple
  or enum dimensions. No schema or Access/Visa change is needed. Existing string-claim tokens are
  cryptographically live for up to five minutes; the new verifier rejects them, so issuer and
  verifier versions must switch together without mixed-version routing. Both are in this Rails
  application. No dual-shape compatibility path is kept. Tests in
  `test/adapters/base_api_authority_token_protocol_test.rb` cover Base App and Base Org and passed
  in the focused run (2026-11-24).

## Closure

- The focused regression command passed again after adding empty cleanup fixtures for passkeys:
  219 runs, 1,811 assertions, zero failures, errors, or skips. The Visa logout file passed
  independently (6 runs, 131 assertions), and the tightened callback invariant passed independently
  (8 runs, 22 assertions).
- The full Rails suite was interrupted after 895.5 seconds at 4,504 runs, 21,282 assertions,
  34 failures, 1,501 errors, and zero skips. The output contained repeated foreign-key fixture
  errors, strict-loading violations, and failures in unrelated view, controller, and model tests.
  Empty fixtures for the passkey tables and a focused reproducer pass, but the broad suite remains
  unresolved. No database reset was performed.
- The 16-file task-scoped RuboCop run passed. Repository-wide RuboCop inspected 3,037 files and
  reported 59 offenses. The Brakeman wrapper failed in `ensure_latest` with a nil release date;
  direct Brakeman scanned the tree and exited 3 for four weak `Unscoped Find` warnings.
- Development and test middleware construction passed with `TrustedForwardedHeaders` first.
  Production middleware construction remains blocked because no production database provider is
  configured. [Closeout evidence](../../evidence/2026-11-24-security-audit-remediation-B8T6.md)
  records commands and results. Keep this spec open until broad runtime verification, production
  middleware construction, and repository-wide security checks are resolved.

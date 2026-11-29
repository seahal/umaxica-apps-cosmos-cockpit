# CSRF rescue handling bypasses the diagnostic log allowlist

- **ID:** SEC-2026-11-29-06
- **Title:** `rescue_from_handled` can emit raw Origin and base URL outside the CSRF redaction
  boundary
- **Classification:** Vulnerability
- **Status:** Open
- **Severity:** Low
- **Confidence:** Likely

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-16.2.1, v5.0.0-16.4.1 and v5.0.0-16.5.1.
- OWASP WSTG 4.2: 4.8.1.
- MITRE CWE-532: Insertion of Sensitive Information into Log File.
- Repository contract: `docs/security/observability-boundary.md:126-150`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `config/application.rb:171-182` disables Rails' dedicated CSRF warning to avoid raw Origin/base
  URL logging.
- `docs/security/observability-boundary.md:126-150` describes the allowlisted subscriber as the
  single CSRF record.
- `test/integration/csrf_notification_emission_test.rb:86-98` documents that
  `rescue_from_handled.action_controller` prints the same raw warning and excludes that line from
  the assertion.
- CSRF exceptions use `rescue_from` at `app/controllers/base/app/application_controller.rb:60`,
  `app/controllers/base/org/application_controller.rb:60` and the other surface roots.

## Description

The dedicated warning flag does not cover the separate handled-exception notification. An Origin
mismatch can therefore emit attacker-controlled Origin and request base URL outside `JitLogEvent`
and `ObservabilityRedactor`, contradicting the documented single-record boundary. Actual production
output was not captured.

## Root Cause

Redaction was applied to the dedicated CSRF warning and subscriber but not to Rails'
`rescue_from_handled` diagnostic path.

## Preconditions

A request causes an Origin-mismatch CSRF exception handled by `rescue_from`, and the environment
emits handled-exception diagnostics.

## Impact

Untrusted diagnostic text and internal base URL information can enter application logs without the
intended field allowlist. No credential disclosure was established.

## Likelihood

Likely wherever handled-exception logging is enabled. Production logger configuration and downstream
retention remain unverified.

## Remediation

Redact or replace this handled-exception subscriber output with allowlisted exception class,
controller and action metadata. Do not broadly suppress unrelated handled-exception diagnostics.

## Acceptance Criteria

An Origin-mismatch request produces the allowlisted CSRF event and no raw Origin or base URL in
application output. Other handled exceptions retain useful sanitized diagnostics.

## Regression Tests

- Remove the rescue-line exclusion in `test/integration/csrf_notification_emission_test.rb`.
- Assert complete captured output excludes attacker Origin and base URL across relevant HTML and
  JSON surfaces.
- Retain a separate assertion for sanitized non-CSRF handled exceptions.

# First-method and passkey enrollment secrets are placed in URLs

- **ID:** SEC-2026-11-29-17
- **Title:** Enrollment attempt and result references persist in browser history contrary to
  contract
- **Classification:** Security Requirement Gap
- **Status:** Open
- **Severity:** Low
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-14.2.1 and v5.0.0-14.3.2.
- OWASP WSTG 4.2: 4.4.6 and 4.6.4.
- RFC 9700, section 4.3 (credential leakage through browser history).
- Accepted contracts: `specs/base-app-first-step-up-method/spec.md:18-19` (AC-4) and
  `specs/base-app-passkey-addition/plan.md:202`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `app/controllers/base/app/identity/first_enrollments/admissions_controller.rb:29-33` puts
  `attempt_ref` in the Access redirect query.
- `app/controllers/base/app/identity/first_enrollments/completions_controller.rb:13-17` reads
  `result_ref` from the completion URL, and
  `app/views/base/app/identity/first_enrollments/completions/show.html.erb:2-4` transfers it to the
  POST form.
- `app/controllers/base/app/identity/passkey/enrollments_controller.rb:45-49` and
  `app/controllers/base/app/identity/passkey/enrollment/completions_controller.rb:18-24,42-45`
  repeat the pattern; `app/views/base/app/identity/passkey/enrollment/completions/show.html.erb:2-4`
  carries the reference into the form.
- `config/initializers/filter_parameter_logging.rb:4-7` and `lib/observability_redactor.rb:14-18`
  redact diagnostics but cannot remove browser history.
- The safer existing pattern appears in
  `specs/base-app-social-identity-management/contracts/settings-link-draft.md:61-72`: a public flow
  handle is carried while the result reference is reconstructed server-side.

## Description

Opaque enrollment proof references travel as query parameters and remain in completion links and
browser history. `no-store` and `no-referrer` reduce caching and outbound leakage but do not erase
those URLs. The result reference alone is insufficient because RP session, browser, CSRF, expiry and
attempt bindings remain enforced.

## Root Cause

The newer flows transport raw attempt and result references instead of a non-authorizing public flow
handle with server-side reference reconstruction.

## Preconditions

A copied link, browser profile, history, screenshot or crash report discloses the URL. Additional
session and browser authority is required for credential completion.

## Impact

Sensitive ceremony material is exposed contrary to contract, enabling possible ceremony interference
or denial when another party can bind the attempt first. Direct account takeover was not
established.

## Likelihood

Possible on shared or copied browser state. Real browser-history behavior and exploitation were not
tested.

## Remediation

Carry only a non-secret flow identifier and version. Resolve the attempt using current Client, RP
session, method, browser binding and candidate; recompute the result reference server-side and
verify its stored digest before rendering the POST form. Return to a clean URL after completion.

## Acceptance Criteria

No start or completion URL contains `attempt_ref` or `result_ref`. The form receives the correct
server-derived reference, all ownership/replay checks remain effective, and raw references are
absent from browser history and diagnostics.

## Regression Tests

- Assert redirect locations contain only the approved public handle.
- Assert the GET form's reconstructed reference matches the stored digest.
- Cover wrong session, browser, account, method, expiry and replay.
- Verify browser history retains neither raw reference while `no-store`, `no-referrer`, CSRF and
  idempotent completion remain intact.

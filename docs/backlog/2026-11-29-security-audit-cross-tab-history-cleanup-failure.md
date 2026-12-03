# Cross-tab history cleanup reloads after clearing fails

- **ID:** SEC-2026-11-29-04
- **Title:** Failed Inertia history eviction is followed by unconditional success-path reload
- **Classification:** Vulnerability
- **Status:** Open
- **Severity:** Low
- **Confidence:** Likely

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-14.3.1 and v5.0.0-16.5.2.
- OWASP WSTG 4.2: 4.11.12 and 4.8.1.
- Related but distinct server/logout paths:
  `docs/backlog/2026-11-22-security-audit-session-reset-and-inertia-history-boundaries.md` and
  `docs/backlog/2026-11-22-security-audit-visa-logout-inertia-history-cleanup.md`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `src/entrypoints/base/session_tabs.ts:3-12` catches a failed dynamic import or
  `router.clearHistory()` rejection and unconditionally reloads in `finally`.
- `src/features/base/session_tabs.ts:81-87` invokes the callback for the initiating tab.
- `config/initializers/inertia_rails.rb:8` enables encrypted history, so clearing remains necessary
  to evict retained authenticated props.
- `gait/entrypoints/session_tabs.test.ts:3-29` covers only successful clearing before reload.

## Description

After rotation or sign-out, a tab with sensitive Inertia history reloads even if import or clearing
fails because of deployment, network, CSP or runtime errors. Back navigation can still restore the
retained page on a shared browser. Server-side session revocation remains effective.

## Root Cause

Best-effort error swallowing is followed by unconditional success-path navigation, so cleanup
failure is indistinguishable from successful eviction.

## Preconditions

Another tab retains authenticated history and import or `clearHistory()` rejects. A person later
uses the same browser profile and Back navigation.

## Impact

Limited disclosure of previously rendered authenticated page data despite sign-out or rotation.

## Likelihood

Conditional on a cleanup failure and subsequent local browser use; no live-browser reproduction was
performed.

## Remediation

Do not treat cleanup as complete until clearing succeeds. Keep failure observable and retry or use a
verified storage-eviction fallback before reloading. Do not emit a success signal after failure.

## Acceptance Criteria

Import or clearing failure never causes the success-path reload. A later successful clear permits
exactly one reload, while existing successful rotation and sign-out behavior is unchanged.

## Regression Tests

- Mock dynamic-import and `clearHistory()` rejection independently for initiating and receiving
  tabs.
- Assert no reload and no success signal on either failure.
- Retain the success-order assertion and add a retry-then-success case.

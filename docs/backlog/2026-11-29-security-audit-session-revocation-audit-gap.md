# Revoking other sessions produces no durable revocation event

- **ID:** SEC-2026-11-29-05
- **Title:** Single and bulk session revocation bypass the durable Chronicle audit boundary
- **Classification:** Security Requirement Gap
- **Status:** Open
- **Severity:** Medium
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-16.3.1 and v5.0.0-16.3.2.
- NIST SP 800-53 Rev. 5, AU control family.
- Repository contract: `docs/security/observability-boundary.md:234-265,317-326` and
  `adr/application-logging-boundary.md:60-79`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `app/operations/base_app_other_sessions_revoker.rb:38-42` revokes each selected session and
  refresh credential without a Chronicle or outbox write.
- `app/models/client_chronicle_event.rb:43` defines `SESSION_REVOKED`.
- `app/presenters/base/identity/activity_log_presenter.rb:26` expects that event in user activity.
- `test/integration/base_preference_zenith_identity_test.rb:371-388` verifies revocation and refresh
  deletion but no audit record.

## Description

Successful single-session and all-other-sessions revocation retain `revoked_at` but no durable event
associating the initiating actor/current session with the target or bulk operation. The activity
taxonomy therefore lacks a producer for this security action.

## Root Cause

The new operation implements authority mutation without connecting it to the established durable
audit/outbox boundary and its cross-database recovery semantics.

## Preconditions

A user successfully revokes one or all other sessions. No attacker action is required for the
accountability gap to occur.

## Impact

Compromise investigation and user-visible activity review cannot establish who initiated revocation
or the intended target/bulk operation from the authoritative event stream.

## Likelihood

Occurs on every successful use of this operation unless another unobserved producer exists; the
reviewed path contains none.

## Remediation

Record sanitized `SESSION_REVOKED` events through Chronicle/outbox with initiating actor/session,
target or bulk reference, count and occurrence time. Define recovery across RP and Chronicle
databases so audit failure cannot silently become unaudited success. Exclude cookies, CSRF values
and refresh credentials.

## Acceptance Criteria

Single and bulk revocation create exactly the intended durable events. Denied, expired,
current-session and invalid-target attempts create none. Audit failure follows the defined
rollback/outbox path, and the activity view can display the event.

## Regression Tests

- Assert event count, actor/target references and sanitized context for single and bulk success.
- Assert no success event for denial, expiry, current-session and invalid targets.
- Inject audit-write failure and verify rollback/recovery without manufacturing success through a
  mock of the behavior being verified.

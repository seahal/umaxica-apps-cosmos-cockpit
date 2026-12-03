# First-method completion can be recorded without installing the credential

- **ID:** SEC-2026-11-29-15
- **Title:** Cross-database completion can record success without installing the credential
- **Classification:** Architectural Weakness
- **Status:** Open
- **Severity:** Low
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-2.3.3, v5.0.0-15.4.2 and v5.0.0-16.5.2.
- OWASP WSTG 4.2: 4.10.3.
- MITRE CWE-703: Improper Check or Handling of Exceptional Conditions.
- Accepted contract: `specs/base-app-first-step-up-method/spec.md:15-19` (AC-3 and AC-4).

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `app/operations/rp_first_method_enrollment.rb:72-95` writes the credential and then calls
  `enrollment.complete!`.
- `app/operations/rp_first_method_enrollment.rb:106-120` opens RP and AppZenith contexts and an
  actor lock, but no AppPrincipal transaction covering the credential and the AppZenith receipt.
- `app/models/client_first_method_enrollment.rb:3` is AppZenith-backed; `app/models/client.rb:75`,
  `app/models/client_email.rb:44` and `app/models/client_totp_credential.rb:32` establish the
  separate credential ownership.
- `app/operations/rp_first_method_enrollment.rb:77-79` returns success for a completed receipt.
  `app/queries/step_up_bootstrap_eligibility_query.rb:16-18` suppresses later bootstrap after
  completed history.

## Description

The AppZenith completion update can commit before the AppPrincipal credential transaction commits.
If the latter fails, durable state says registration completed although the credential is absent. A
retry returns success from the receipt and completed history blocks another first-method attempt.

## Root Cause

The operation treats locks and nested connection blocks as though they provide a cross-database
atomic commit. They do not establish one transaction or a recovery protocol across AppPrincipal and
AppZenith.

## Preconditions

The AppZenith receipt update succeeds and the subsequent AppPrincipal commit fails because of a
database, connection, deployment or crash failure. An attacker-controlled failure was not
established.

## Impact

The account can be left without its supported first-method credential or recovery path while callers
receive a false successful completion. This is principally integrity and account-availability
impact.

## Likelihood

Low and failure-window dependent. The ordering is source-confirmed, but no independent-connection
crash or commit-failure test was executed.

## Remediation

Make the AppPrincipal credential and durable audit/receipt commit authoritative, then reconcile the
AppZenith completion from that committed fact through an explicit recovery/outbox protocol. A
completed receipt without its credential must not return success or permanently suppress recovery.

## Acceptance Criteria

A principal commit failure never yields a false successful response. Retry installs exactly one
credential, and credential, enrollment and durable history converge after recovery for both email
and TOTP.

## Regression Tests

- Use independent connections to fail after receipt completion but before principal commit.
- Retry and assert one credential, one successful receipt and no duplicate history.
- Cover both email and TOTP, idempotent success and recovery from every partial state.
- Verify that a `completed` receipt lacking its credential is rejected or reconciled, not trusted.

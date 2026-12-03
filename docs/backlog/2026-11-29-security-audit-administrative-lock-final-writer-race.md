# Administrative lock can be bypassed by an in-flight credential mutation

- **ID:** SEC-2026-11-29-16
- **Title:** Final writers do not recheck administrative lock and credential cutoff at commit
- **Classification:** Vulnerability
- **Status:** Open
- **Severity:** Low (CVSS-B 2.3; `CVSS:4.0/AV:N/AC:L/AT:P/PR:L/UI:N/VC:N/VI:L/VA:N/SC:N/SI:N/SA:N`)
- **Confidence:** Likely

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-8.3.2 (L3) and v5.0.0-15.4.2 (L3).
- OWASP WSTG 4.2: 4.5.2 and 4.10.3.
- MITRE CWE-367: Time-of-check Time-of-use Race Condition.
- Accepted decision: `adr/administrative-access-lock.md:48-62`.
- Related, non-duplicate scope: `docs/backlog/2026-11-18-administrative-lock-session-revocation.md`
  and `docs/backlog/2026-10-22-pre-stop-jwt-accepted-after-operator-restore.md`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `app/services/administrative_access_lock.rb:35-56` sets administrative state and
  `token_valid_after_at`, and records an authentication stop.
- `app/operations/rp_social_link_finalizer.rb:55-93` commits after checking only `sign_in_allowed?`;
  `app/operations/rp_social_link_finalizer.rb:95-106` checks the RP session and principal without
  `access_enabled?` or `token_valid_after_at`.
- `app/adapters/step_up_evidence_verifier.rb:23-43` checks login eligibility and evidence freshness
  without administrative state or cutoff checks.
- `app/operations/base_app_social_unlink_operation.rb:47-60,73-80` relies on that verifier before
  its mutation.

## Description

A request can begin with valid authority, pause before writer acquisition, and then commit after an
administrator locks the account if RP stop delivery is delayed. The writer uses lifecycle
eligibility rather than the canonical administrative access state. Old evidence can likewise become
eligible again after a future unlock unless its authentication time is compared with the cutoff.

## Root Cause

Request-time administrative checks and asynchronous RP revocation are treated as sufficient, while
representative final writers do not revalidate canonical access state and evidence freshness under
the same authority boundary as the mutation.

## Preconditions

An authenticated user has an in-flight link, unlink or another covered mutation; the administrative
lock commits before the writer; and RP revocation is delayed. Exploitation requires winning this
ordering, not merely knowing another account identifier.

## Impact

A credential binding or covered mutation can commit after the security freeze. The demonstrated
mutation impact is limited; no general unauthenticated account-linking path was found.

## Likelihood

Conditional on an in-flight request and delayed stop delivery. Static reachability supports the
finding, but the race was not executed.

## Remediation

Under the Client lock, refuse when `access_enabled?` is false. Recheck session/evidence `auth_time`
against `access_token_stale_for_administrative_lock?`. Apply the central check in
`StepUpEvidenceVerifier` and an equivalent session-evidence check in `RpSocialLinkFinalizer`, whose
completion intentionally does not require unexpired step-up evidence.

## Acceptance Criteria

A lock committed before writer acquisition prevents mutation even while the RP row remains active. A
lock/unlock cycle cannot revive old session or step-up evidence. Valid current requests remain
idempotent, and refusal creates neither binding nor audit success.

## Regression Tests

- Pause immediately before Client-lock acquisition, commit the lock on another connection, then
  resume and assert no mutation.
- Repeat for link, unlink and another `StepUpEvidenceVerifier` caller.
- Cover lock-before-request, lock-before-commit, delayed revocation and unlock with old evidence.
- Preserve live-session, cross-account, replay and successful-owner cases.

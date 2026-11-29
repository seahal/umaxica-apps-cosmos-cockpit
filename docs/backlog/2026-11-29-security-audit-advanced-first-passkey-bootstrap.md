# Advanced-mode clients can use the Normal-only first-passkey bootstrap

- **ID:** SEC-2026-11-29-14
- **Title:** Advanced-mode clients can use the Normal-only first-passkey bootstrap
- **Classification:** Vulnerability
- **Status:** Open
- **Severity:** Medium (CVSS-B 5.3;
  `CVSS:4.0/AV:N/AC:L/AT:N/PR:L/UI:N/VC:N/VI:L/VA:N/SC:N/SI:N/SA:N`)
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-8.2.1, v5.0.0-8.3.1 and v5.0.0-15.4.2.
- OWASP WSTG 4.2: 4.5.2 and 4.10.6.
- OWASP API Security Top 10 2023: API5.
- MITRE CWE-862: Missing Authorization.
- Accepted contract: `specs/base-app-first-step-up-method/spec.md:6-21` and
  `docs/checklists/authorization.md:37-40` (AUTHZ-9).

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus pre-existing uncommitted
changes; deployment is unverified.

- `specs/base-app-first-step-up-method/spec.md:6-21` restricts this exception to Normal clients and
  leaves Advanced enrollment under its existing policy.
- `app/controllers/base/app/identity/passkey/enrollments_controller.rb:19-43,62-65` selects the
  bootstrap without checking Security Mode.
- `app/operations/rp_passkey_enrollment_issuer.rb:76-84` and
  `app/operations/rp_passkey_enrollment_finalizer.rb:62-78` use the shared eligibility predicate,
  which checks credential history but not mode in
  `app/queries/step_up_bootstrap_eligibility_query.rb:9-27`.
- `test/operations/rp_passkey_enrollment_issuer_test.rb:10,38-55` constructs Normal clients.
  `test/controllers/base/app/first_method_enrollments_test.rb:39-47` tests Advanced refusal for
  email/TOTP, not passkeys.

## Description

An authenticated Advanced client with no credential history and an eligible non-Secret RP session
can enter and complete first-passkey bootstrap without the Step-Up required by the accepted
Normal-only exception. The resulting passkey belongs to that caller, so the demonstrated impact is
enrollment policy bypass rather than cross-account takeover.

## Root Cause

Security Mode is enforced in the email/TOTP authority wrapper but is absent from the shared
bootstrap eligibility predicate used by passkey issuance and finalization.

## Preconditions

The attacker has a valid Advanced-mode account and eligible RP session, no credential history, and
can reach the affected uncommitted enrollment flow.

## Impact

Unauthorized creation of an authentication factor under a policy that should require the existing
Advanced enrollment authorization. Subsequent impact depends on how that new credential is accepted
by Access.

## Likelihood

Likely when the affected flow is released to an eligible Advanced client. No runtime exploit or real
WebAuthn ceremony was performed.

## Remediation

Enforce Normal mode centrally in `StepUpBootstrapEligibilityQuery.for_app_session?` and preserve the
recheck under the Client lock at both issuance and finalization. Keep Advanced enrollment on its
existing authorized path; do not infer eligibility from absent credential history alone.

## Acceptance Criteria

Advanced issuance and finalization are refused without creating an attempt or passkey. Switching
from Normal to Advanced after issuance also prevents finalization. Eligible Normal bootstrap remains
successful and still creates exactly one passkey.

## Regression Tests

- Exercise Advanced `GET` and `POST` enrollment through the public controller boundary.
- Change Normal to Advanced between issuance and completion and assert refusal with no credential.
- Cover existing credential history, ineligible sessions and successful Normal bootstrap.
- Assert both the initial eligibility check and the locked finalization check enforce mode.

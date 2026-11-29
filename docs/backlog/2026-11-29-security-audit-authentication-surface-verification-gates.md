# Authentication-surface security review gates fail on the current working tree

- **ID:** SEC-2026-11-29-01
- **Title:** New public and private authentication routes fail mandatory review inventories
- **Classification:** Insufficient Verification
- **Status:** Open
- **Severity:** Medium
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-3.5.1, v5.0.0-8.2.1 and v5.0.0-8.3.1.
- OWASP WSTG 4.2: 4.1.6, 4.4.4, 4.5.2 and 4.6.5.
- OWASP API Security Top 10 2023: API1, API2, API5, API8 and API9.
- Repository contracts: [Public Entrypoints](../security/public-entrypoints.md) and
  [Authorization checklist](../checklists/authorization.md).

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus the pre-existing uncommitted
working tree. The affected route and controller changes are uncommitted; this finding does not
establish that they are deployed.

- `test/unit/security/public_entrypoint_inventory_test.rb:58-67` requires every public route to have
  a documented category, while `docs/security/public-entrypoints.md:23-44` defines the approved
  inventory and default-deny rule. The current test reports four uncategorized routes: `GET` and
  `POST /ceremony/:binding_ref/confirmation`, and `POST /api/v0/client-authentication-proof`.
- `test/unit/security/action_policy_usage_test.rb:108-113` requires private mutations to call
  `authorize!` or have a reviewed exception. It currently identifies
  `app/controllers/base/app/identity/first_enrollments/admissions_controller.rb#create`,
  `app/controllers/base/app/identity/first_enrollments/completions_controller.rb#create`, and
  `app/controllers/base/app/identity/sessions_controller.rb#destroy`.
- `app/controllers/base/app/registration/email_credentials_controller.rb:11` introduces
  `skip_forgery_protection`. This is rejected by
  `test/unit/security/skip_forgery_protection_usage_test.rb:17-34` and
  `test/security/invariants/csrf_acceptance_override_invariant_test.rb:39-52`.
- Local execution of `bin/rails test test/unit/security test/security` completed 224 runs and 4,990
  assertions with eight failures, no errors and no skips. The failures above are a subset of that
  result; unrelated redirect, region-classification and root-response failures are not merged into
  this finding.

## Description

The current authentication-related changes are not synchronized with the repository's mandatory
public-entrypoint, explicit-authorization and CSRF review controls. Some affected endpoints are
public protocol handlers and others are authenticated credential or session mutations. The failed
checks prove that the required review boundary is unresolved; they do not, by themselves, prove an
exploitable authentication or authorization bypass.

## Root Cause

New route and controller work has been introduced without completing the corresponding security
inventory and exception decisions in the same change. In particular, a non-browser ceremony handler
uses a browser-CSRF exemption without first having an accepted protocol-specific admission contract.

## Preconditions

- The affected uncommitted code must be included in a build or release candidate.
- A reviewer or release process must rely on the repository security suite to detect unreviewed
  authentication-surface changes.

## Impact

The current tree cannot provide the intended mechanical assurance over anonymous attack surface,
operation-level authorization and CSRF admission. Releasing in this state could let a route security
model change without the required owner review. Actual unauthorized account or session modification
remains unverified.

## Likelihood

High that the failures block a correctly enforced CI gate. The likelihood of a resulting exploitable
request is unverified and must be assessed separately for each protocol handler.

## Remediation

1. Classify each new public route in the public-entrypoint contract, including its caller,
   authentication proof, CSRF model, rate limits and failure behavior; otherwise make it private or
   deny it.
2. Add explicit operation authorization to the three private mutations, or document a narrow
   exception that identifies the equivalent ceremony-state and ownership enforcement in the called
   operation. Do not suppress the test to conceal a missing check.
3. Remove the registration CSRF exemption for browser cookie requests. If this is exclusively a
   server-to-server signed-message endpoint, separate that trust boundary from browser session
   handling and obtain an explicit reviewed exception with bounded content and replay controls.
4. Re-run the focused security suites and the route/controller tests for each affected flow before
   release.

## Acceptance Criteria

- Every public route has a current documented security category, and no private route matches a
  public category.
- Every private credential or session mutation has explicit, testable actor and ownership
  authorization or an accepted equivalent-boundary exception.
- No unreviewed CSRF exemption remains; browser mutations require the established CSRF controls.
- The identified inventory/CSRF tests and the affected end-to-end controller tests pass without
  weakening their assertions.

## Regression Tests

- Enumerate routes and assert that all four reported public endpoints have the intended
  authentication mode and documentation category.
- For each first-enrollment and session mutation, test missing authentication, a different actor, a
  different session, replay and a successful owner request.
- For the registration endpoint, test cross-site browser POSTs without a valid token, invalid and
  replayed protocol proofs, and the intended non-browser success case.
- Run `bin/rails test test/unit/security test/security` in CI with failure-on-warning behavior
  preserved.

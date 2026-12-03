# Base App Passkey Management Plan

Status: accepted with [spec](spec.md) revision 2 (owner, 2026-11-23). Names of new records,
operations and API fields are working names until implementation review.

## Carried-forward knowledge

| Former property | Source | Current binding |
| --- | --- | --- |
| Auth verifies the attestation and stores only a candidate; Base alone makes it effective | `f56c805bc`: `IdentityPasskeyRegistrationVerificationCommitter`, `IdentityPasskeyRegistrationFinalCommitter` | Access verifies and submits a candidate; Governance finalizes on the browser's return (`AC-3`) |
| One transaction-bound registration unit (`credential_registration` step-up transaction) | `f56c805bc`: `ClientStepUpCeremonyTransaction` | A Governance registration attempt bound to the RP session (`D-3`) |
| Live session recheck through root token and device session | `f56c805bc`: `ClientPasskeyPolicy#management_authorized?` | Live `RpBaseAppSession` and OP binding recheck, as in `StepUpEvidenceVerifier` |
| Consumed transaction returns the existing credential | `f56c805bc`: `existing_credential!` | Attempt reference as `operation_ref`, matched against the partial unique outbox index |
| Principal locks first, source commit while authority locks are held, finalization after it, receipt-backed recovery | [O-10 receipts](../op-mediated-step-up/contracts/o10-registration-source-receipts.md) | Lock order and registration commit order below |
| Refuse a caller-owned outer transaction | `require_independent_ticket_commit!` | Same check before any registration or removal commit |
| Removal: actor lock, owned passkey lock, evidence recheck, receipt, delete; lost acknowledgement resolved by receipt plus absence | [lock-order inventory](../op-mediated-step-up/contracts/lock-order-inventory.md), passkey removal row | Removal commit order below, without the former freshness invalidation (`D-7`) |
| Registration never grants step-up freshness | former ticket policy (`aal: none`, `step_up_required: false`) | The attempt never installs `RpBaseAppSessionStepUpEvidence` (`AC-3`) |

Not carried forward: the OIDC authorization request with step-up claims and
`purpose: "passkey_registration"`, which mixed registration with step-up; the shared root token; and
`ClientPasskeyPolicy#management_requirement`.

## Lock order and live authority

Every writer in this change takes its locks in one order, matching the login finalizer
(`BaseFapiLoginFinalizer` locks the Client, then the RP `sid` and binding) and O-10:

1. principal rows: the Client, then the owned passkey when one is targeted;
2. RP rows: the OP session binding, then the RP session, then the registration attempt when one is
   involved.

The binding and session locks (at least `FOR SHARE`) are held until the principal transaction has
committed. `RpBaseSessionSignOut` locks the binding and the session `FOR UPDATE`, so a revocation and
a credential change serialize: a revocation that commits first makes the writer refuse, and a
writer that commits first is followed by an effective revocation. Reading the RP session without a
lock, as `StepUpEvidenceVerifier` does today, is not sufficient on its own. `StepUpEvidenceInstaller`
locks binding, session and state and reads the Client without a lock; it must keep doing so, because
adding a Client lock there would invert this order.

Each writer refuses a caller-owned outer transaction on either database before taking any lock;
`requires_new` does not guarantee an independent commit.

## Registration

### Attempt states

`issued` → `admitted` (Access fetched it) → `candidate_received` → `completed`. Terminal refusals:
`cancelled`, `expired`, `refused`. Every transition is recorded with its reason, following
`RpStepUpState` and `docs/mermaid/README.md`. A new transition inventory under `docs/mermaid/` is
part of this work.

The attempt row holds the Client reference, RP session, state, the digests of the attempt and result
references, the browser binding digest, expiry, and, once received, the candidate's public
credential material and its digest. All state is explicit in NOT NULL columns or a status reference;
no column is NULL to encode a state. No raw challenge, raw attempt reference or raw result reference
is persisted.

### Flow

1. Governance list action (POST, RP session, step-up evidence whose `amr` the current Security Mode
   allows): lock the Client, then the RP binding and session; check capacity as retained passkeys
   plus unfinished attempts (`AC-1`, `D-6`); create the attempt; redirect the browser to Access with
   an opaque, single-use attempt reference. The Client lock serializes concurrent starts. Set the
   browser binding as the step-up start does.
2. Access admission: Access calls Governance with a new signed operation, working name
   `settings_passkey_admission` (attempt reference, Access ceremony binding). Governance returns
   `sub`, `webauthn_user_handle`, excluded credential IDs and the deadline, and moves the attempt to
   `admitted`. A second admission of the same attempt is refused.
3. Access ceremony: issue a challenge bound to the attempt and the Access ceremony session, then
   verify the attestation with the existing `Webauthn::RegistrationVerifier`, passing the excluded
   credential IDs to `options_for`.
4. Candidate submission: Access calls a new signed operation, working name
   `settings_passkey_candidate` (attempt reference, `sub` and credential fields equivalent to
   `registration_credential` without the sign-up fields). Governance stores the candidate and its
   digest, moves the attempt to `candidate_received`, and returns the result reference. The result
   reference is derived as an HMAC of the attempt reference and the candidate digest under a
   dedicated server-side key derived from the required Rails secret using an enrollment-specific salt. Only its
   digest is stored. A resubmission of the identical candidate in a new signed request therefore
   receives the same reference after a lost response; a different candidate is refused.
5. Return: Access redirects the browser to a fixed Governance completion path on the configured
   `BASE_APP` origin. Whether this is a direct redirect or a Jump with its own signed purpose is
   settled in units 5 and 6; the existing `AUTH_APP` → `BASE_APP` Jump edge serves
   `reauthentication_result` and is not assumed to cover this path.
6. Governance completion: the GET only renders a page that submits the result reference by POST.
   The POST is protected by the RP session's CSRF check and commits as below, then redirects to the
   list. The completion page sends `Referrer-Policy: no-referrer` and is not kept in the Inertia
   history.

The attempt and result reference parameter names are added explicitly to
`config/initializers/filter_parameter_logging.rb`, and they are kept out of exception messages,
audit metadata and proxy-visible paths where a POST body can carry them. Audit records carry only
stable references.

### Commit and recovery order

Following O-10, with the lock order above:

1. Refuse a caller-owned outer transaction.
2. Open the RP transaction, then the principal transaction. Acquire the Client lock first,
   followed by the RP binding, session and attempt locks.
3. Look up an exact receipt first: a `passkey.registered.settings` outbox row whose `operation_ref`
   is the attempt reference, with the same surface and actor reference. If it exists, skip to
   step 6. The candidate is fixed on the attempt before any commit, so the receipt proves that this
   attempt committed even if its credential was removed later.
4. Otherwise recheck the RP session and binding, the Client, the attempt state, the result-reference
   digest and the expiry, then call `PasskeyRegistrationOperation`.
5. Commit the principal transaction while the RP locks are held.
6. Move the attempt to `completed` and commit the RP transaction.
7. If step 6 or any acknowledgement fails, a retry reaches step 3 and finalizes from the receipt
   without another insert, even after the attempt deadline. A missing or unreadable receipt is
   indeterminate, never a rollback.

`RpPasskeyEnrollmentFinalizer` owns the receipt lookup because it verifies the RP attempt and can
recover after the passkey has been removed. It supplies the attempt's public ID as the
`operation_ref` to `PasskeyRegistrationOperation`, which atomically writes the credential and
its receipt. Recovery depends on the outbox row outliving the attempt's recovery window.
`PasskeyAuditDeliveryJob` only sets `acknowledged_at`; confirm before activation that no retention
or withdrawal path (`WithdrawalPersonalDataAnonymizer` writes passkey outbox rows) removes or
rewrites a receipt within that window.

## Removal

1. Refuse a caller-owned outer transaction.
2. Open the RP transaction, then open the principal transaction. Acquire the Client lock first,
   then lock the passkey in the Client's inventory by `public_id`.
3. Lock the RP binding and session. Recheck them and the step-up evidence
   row, and check that the evidence `amr` is allowed by the Client's current Security Mode under
   `BaseStepUpMethodPolicy` (`AC-7`).
4. Evaluate the corrected inventory and the `ADVANCED` count inside the principal transaction
   (`AC-8`).
5. Write `passkey.removed` with a fresh, non-empty `operation_ref`, delete the passkey, and commit the
   principal transaction while the RP locks are held. Then end the RP transaction.
6. On a lost acknowledgement within the same request, read the receipt on a fresh connection: a
   matching `operation_ref` together with the passkey's absence proves the removal. A later, separate
   request has no such reference; it finds no passkey and changes nothing (`AC-10`).

Do not call `CredentialSecurityTransition`. Removal writers for TOTP, email and Secret must take the
same Client lock when they are implemented.

## Inventory correction

- Count sign-in methods from the realm and Security Mode table of `D-4`. Access OAuth middleware
  can serve Google and Apple sign-in before the Rails fallback runs. A linked identity alone does
  not establish availability. Record the evidence required to count each provider for the target
  environment and account before exposing removal.
- Filter step-up methods through `BaseStepUpMethodPolicy` for the Client's Security Mode.
- Count a method only under the conditions its live path applies. For step-up email, align with the
  selection in `ClientAuthenticationProofCommitter.step_up_email_client` and the email choice it
  makes, not only the stored email status.
- Make the `ADVANCED` passkey count use the inventory's active-passkey definition, including
  `discard_at`.
- Existing NULL-encoded checks (`uv_verified_at`, `step_up_otp_locked_until`) stay as they are; new
  records and events in this change do not extend that pattern.

## Detail and rename

Resolve, authorize and check step-up once per request in `BaseIdentityPasskeyManagement` for `show`,
`edit` and `update`, and keep a separate live recheck at the locked write under the lock order
above. Remove the unreachable `step_up_requirement` override from the App controller. Return refusals
as the result of the locked block instead of leaving it with `return`. Validate the name length
decided in `D-5`. Keep these changes on the App surface: the Org controller keeps `external_id`
references and gains no name limit, removal or registration link from this change; run the Org
passkey tests as a regression check.

## Units

Each unit leaves a coherent state and states its verification.

1. Detail and rename cleanup (`AC-6`); controller tests for rename and an Org regression run.
   Needs `D-5`.
2. Inventory correction and removal guard (`AC-8`); query and policy tests at each boundary,
   including the live email conditions. Needs `D-4`.
3. Removal (`AC-7`, `AC-9` to `AC-11`); controller tests and independent-connection tests for
   concurrent removal and for both orders of the revocation race. Needs unit 2 and `D-7`.
4. Governance attempt, completion route and the two API operations (`AC-1`, `AC-3`, `AC-4`).
   Needs `D-1`, `D-3` and `D-6`.
5. Access admission, ceremony and candidate submission (`AC-2`), in the Access repository. Needs
   unit 4. `D-2` is resolved: no OP `sid` match is available, so the return leg is the browser
   binding. Settle the return path to Governance here.
6. List entry link and browser flow (`AC-5`), only after units 4 and 5 pass.
7. Documentation (`AC-12`), the attempt transition inventory and the API contract record.

Units 1 to 3 do not depend on Access and can proceed first. Units 2 and 3 must precede the list
entry link so that a registration cannot outpace a correct removal guard.

## Implementation requirements from the independent review

These items refine the implementation plan. AC-1 through AC-12 and D-1 through D-7 remain in force.
Start with the independent detail and rename cleanup in unit 1. Resolve shared commit mechanics
before adding its locked write recheck or implementing the registration and removal committers.
The review reported 59 tests with two strict-loading errors in physical-deletion cases. Those
errors demonstrate the association loading problem. The child record's model and foreign key
independently establish the deletion restriction. The test results have not been rerun here.

| Review | Units | Implementation and verification |
| --- | --- | --- |
| F-01 | 3 | Determine the signed child record's retention policy before changing its deletion protection. Exercise removal with a real child record and verify the parent mutation, any child mutation, and the audit event as one transaction. Preserve Chronicle history. |
| F-02 | 4–6 | Include the Access-signed credential record in the settings candidate contract. Verify that it matches the attempt owner, stable user handle, credential ID, and public key. Persist the credential, signed record, and settings audit in one principal transaction. Verify sign-in with the newly added key. |
| F-03 | 2 | Use the D-4 evidence requirement above. Exercise Google or Apple with and without another usable step-up method. Include linked providers that are unavailable in the target environment. |
| F-04 | 2, 4 | Trace how current registration and authentication establish user verification. Treat an unknown legacy UV value separately from a verified fact. Establish the accepted proof before counting a signed record as usable step-up, and test a mix of old and newly registered keys. |
| F-05 | 1, 3, 4 | Define lock acquisition and transaction release independently. Keep Client-first acquisition and RP authority locks through principal commit. Account for the Client lock reacquired by the passkey MFA status callback after commit. Verify that the chosen connection and callback arrangement preserves MFA status updates without reacquiring Client under RP locks. Use independent connections to test both revocation orderings and concurrent credential writes. |
| F-06 | 4–6 | Use a fixed Base App completion path, GET for the handoff and CSRF-protected POST for the write. Validate the selected direct or Jump transport and check that the reference stays out of logs, Referer and browser history. Use the plan's deterministic response and receipt recovery for a lost acknowledgement. |
| F-07 | 3, 4, 6 | Align the consuming operation and verification continuation on whether existing evidence can satisfy the current mode. A rejected method must allow a fresh ceremony without a redirect loop. Keep the evidence session-wide, reusable for 300 seconds, and unchanged by normal removal. |
| F-08 | 2, 3 | Compare usable sign-in and step-up before and after removal using the live method predicates, including retention, email verification and lock state, Secret eligibility, and Security Mode. Check the Advanced minimum under the Client lock. |
| F-09 | 1 | Implement the detail and rename cleanup above. Cover the App name boundary and unchanged-name audit behavior. Verify that Org still resolves by external ID and keeps its existing rename behavior. |
| F-10 | 4, 5 | Isolate the registration browser binding from the step-up binding. Verify that overlapping flows in separate tabs cannot overwrite or satisfy each other's bindings. |
| F-11 | 5 | Apply the fixed, non-identifying App authenticator label from the accepted [account-label ADR](../../adr/passkey-authenticator-account-label.md). Keep the existing WebAuthn user handle. |
| F-12 | 4, 5 | Return all retained credential IDs for exclusion. Serialize capacity reservations on Client and count retained credentials plus unfinished, unexpired attempts. Represent attempt states explicitly and give candidate data its own required fields when present. Test two simultaneous starts at nine retained keys. |
| F-13 | 6, 7 | Give a clear explanation when no currently permitted step-up method is available. Keep first-passkey bootstrap outside this flow. Verify the list-to-registration journey and its refusal paths, and document the current RP evidence contract. |

### Owner decisions for removal

- Ordinary removal deletes the Access-signed child record with its passkey in the same
  transaction. Chronicle history remains. Preserve the record's immutability during its lifetime.
- NORMAL may remove its last passkey when Google or Apple sign-in is confirmed usable in the
  target environment for the account and usable TOTP remains. An unverified provider route does
  not establish sign-in capability.

The positive social case uses a completed Access sign-in for the current Base App RP session
less than 300 seconds before the deletion decision. The verified ID token evidence must name
Google or Apple, and the Client must still have an active binding with a recent successful
authentication for that provider recorded by Governance. Access checks its runtime role,
HTTPS origin, provider configuration and sign-in availability when starting the ceremony.
Governance rechecks the session, binding and usable TOTP under the Client lock. The freshness
window bounds the use of the observed sign-in and does not provide a live provider health check.

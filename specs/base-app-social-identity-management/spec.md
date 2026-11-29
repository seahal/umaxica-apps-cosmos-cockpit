# Base App Social Identity Management

Status: implementing. The owner accepted the purpose, scope and order on 2026-11-23: specify link
and unlink here, implement unlink first. The owner decided `D-1` to `D-3` on the same day, so `AC-1`
to `AC-8` are accepted. The owner approved `D-4` to `D-7` on 2026-11-23. Link criteria `AC-9` to
`AC-16` are accepted for implementation, with provider exposure subject to Access sign-in
verification.

## Purpose

The owner requested that a signed-in Base App user manage Google and Apple sign-in from the Base
identity pages: open a page per provider, pass step-up, and link or unlink that provider, with
explicit outcomes for every refused or failed condition.

The 2026-11-23 amendment of
[identity resolution and credential binding](../../adr/identity-resolution-and-credential-binding.md)
allows one effective binding per Client per provider, and Governance enforces it through the
`(client_id, provider)` partial unique index (migration `20261123084735`). No path currently adds or
releases a binding after sign-up: the former Governance-local settings controllers were removed in
the 2026-11-13 Cosmos split, and Access has no settings link route.

## Scope

In scope, App realm only:

- One Base App page per provider (Google, Apple), linked directly from the identity hub.
- Unlink of the Client's effective binding for that provider, after step-up, from the provider page.
- Link of a new binding for that provider, after step-up, through an Access-owned provider ceremony.
- The Access-to-Governance contract for link (`plan` section below).
- Documentation: the step-up operation inventory, a transition inventory for the link attempt, and
  the current-behavior sections of the security documents.

Excluded: Org and Com (Com has no social sign-in; Org uses Entra); social sign-in itself and the
Access sign-in routes; sign-up enrollment; provider-initiated revocation (Apple server
notifications, see `plans/backlog/2026-10-21-social-provider-account-event-notifications.md`);
calling a provider's token-revocation endpoint; Security Mode changes; session revocation; Activity
Log presentation.

## Accepted decisions this change relies on

- Link and unlink require fresh, account-bound step-up, and unlink keeps the no-lockout guard
  ([social linking ADR](../../adr/social-identity-linking-requires-step-up.md)).
- Base owns the management UI and the operation authorization; Auth (now Access) owns the provider
  ceremony; the authoritative writer accepts the result
  ([OP/Auth/RP separation](../../adr/op-auth-rp-authentication-responsibility-separation.md), path
  B).
- One effective binding per Client per provider; one effective Client per verified issuer and
  subject; released history is kept and never reactivated
  ([credential binding ADR](../../adr/identity-resolution-and-credential-binding.md)).
- Step-up evidence is one fact per RP session, valid until `auth_time + 300` seconds, never consumed
  or bound to an operation; operation binding belongs to each writer
  ([consolidation ADR](../../adr/authentication-security-cycle-consolidation-2026-10-15.md),
  sections 2.3 and 2.4). Its `amr` must be allowed by `BaseStepUpMethodPolicy` for the Client's
  current Security Mode at commit time, as in
  [Base App passkey management](../base-app-passkey-addition/spec.md) `AC-7`.

## Acceptance

### Provider pages

- AC-1. The identity hub's external services section links directly to `/identity/social/google` and
  `/identity/social/apple`. Each page returns to the identity hub. Other provider segments and the
  retired App social identities list return not found. The page requires an authenticated App RP
  session and shows the Client's provider status: linked, not linked, or revoked by the provider (an
  unreleased binding whose state differs from `active`). The page never shows the provider subject,
  issuer, audience or provider email.
- AC-2. The page offers unlink when an unreleased binding exists for that provider, and link when
  none exists, subject to `AC-16`. Opening the provider page and unlink confirmation requires
  step-up through the shared `VerificationBase#require_step_up!` guard, matching the other Base App
  identity management pages. When the Client has no usable step-up method, a document navigation
  goes to the step-up page, which states that no method is registered and offers no ceremony; other
  requests receive that statement as a 422. The page links to first passkey enrollment only when the
  Client never held a credential (`StepUpBootstrapEligibilityQuery`).

### Unlink

- AC-3. Unlink is a CSRF-protected POST from the provider page. It requires the current
  authenticated App RP session and step-up evidence whose `amr` the Client's current Security Mode
  allows. Both are rechecked against the live RP session when the unlink commits. Without valid
  evidence the request starts step-up and returns to the provider page without changing anything.
- AC-4. Unlink releases exactly the Client's unreleased binding for the named provider. It sets
  `released_at` and the state `unlinked` (`D-1`), and writes one `unlinked`
  `ClientSocialAuditOutbox` event in the same principal transaction. The binding of the other
  provider is unchanged.
- AC-5. Unlink is refused, and the account is unchanged, when after it the account would no longer
  satisfy the removal rules of [Base App passkey management](../base-app-passkey-addition/spec.md)
  `AC-8`: sign-in remains possible by a method Access currently accepts, when it was possible
  before, and step-up remains possible by an allowed method, when it was possible before. A social
  identity counts as a sign-in method only while Access serves that provider's sign-in for the App
  realm (`D-4` of that spec).
- AC-6. Concurrent unlinks of the same binding, and an unlink concurrent with a passkey removal or a
  link completion for the same Client, are serialized under the Client lock. Exactly one unlink
  commits one `unlinked` event; no interleaving leaves the account below the `AC-5` rules.
- AC-7. A repeated unlink after success finds no unreleased binding and changes nothing. A lost
  acknowledgement is resolved from the `unlinked` event whose `identity_ref` is the binding,
  together with its `released_at`, without a second event. An unlink with another Client's binding,
  a revoked RP session or expired evidence is refused.
- AC-8. After unlink, existing sessions stay active, the released subject cannot sign in to this
  Client, and a stale provider callback cannot reattach it. The same provider can be linked again
  only through `AC-9` to `AC-15`, creating a new binding row.

### Link (accepted target behavior)

- AC-9. Link starts with a CSRF-protected POST from the provider page under the same session and
  step-up rules as `AC-3`. Under the Client lock it refuses when an unreleased binding for that
  provider exists (including a provider-revoked one, see `D-2`), then creates a short-lived link
  attempt bound to the Client, the provider, the RP session and the browser, and redirects to Access
  with an opaque single-use attempt reference.
- AC-10. Access admits the attempt only through a signed, expiring server-to-server request to
  Governance, which returns the provider and deadline and moves the attempt to `admitted`. A second
  admission is refused. Access then runs the provider's authorization code flow with PKCE, `state`
  and `nonce` bound to the attempt and its own ceremony session, and verifies the ID token (issuer,
  audience, signature, expiry, nonce).
- AC-11. Access submits the verified issuer, subject and audience through a second signed, expiring
  request naming the attempt. Governance stores them as a candidate that cannot authenticate, and
  returns a one-time result reference. A sign-in, sign-up or step-up result cannot complete a link
  attempt, and a link completion creates no step-up evidence and no session.
- AC-12. The binding becomes effective only when the browser holding the initiating RP session
  returns with the result reference by CSRF-protected POST. Under the Client lock and the RP locks,
  Governance rechecks the live session, the attempt and its expiry, then creates the binding and one
  `linked` event in one principal transaction, with the attempt as the operation reference.
- AC-13. Completion is refused, and the account is unchanged, when the verified issuer and subject
  are already effectively bound to any Client, including this one; when this Client gained a binding
  for the provider after the attempt started; when the provider in the candidate differs from the
  attempt; or when the Client cannot sign in (`sign_in_allowed?` false). The refusal does not reveal
  whether the provider account belongs to another Client.
- AC-14. Provider cancellation, provider error, invalid or replayed `state`, expired attempt,
  revoked session, cross-session or cross-browser return all end the attempt without a binding and
  return to the provider page with a non-specific failure.
- AC-15. A replayed or concurrent completion returns the original outcome and cannot create a second
  binding or event; a retry after a lost acknowledgement finalizes from the `linked` receipt.

### Exposure

- AC-16. The provider page enables link submission only after `AC-9` to `AC-15` pass on both sides.
  Until then it renders a disabled link control with an explicit translated reason, without
  rendering a submission form.

## Decisions

Decided by the owner on 2026-11-23: implement unlink first and specify link in the same document;
Google and Apple may both be linked (credential binding ADR amendment); and `D-1` to `D-3` below,
each as recommended.

- D-1 (decided). A user-initiated unlink writes a new explicit state `unlinked`, so persisted state
  does not mix the user's choice with provider-side revocation (`consent_revoked`,
  `account_deleted`). This adds `unlinked` to `ClientExternalIdentity::STATES` and to the
  `chk_client_external_identities_state` check constraint, and needs a transition inventory for the
  binding state under `docs/mermaid/`. The withdrawal anonymizer keeps its current release and
  deletion; this change does not alter it.
- D-2 (decided). An unreleased provider-revoked binding (`consent_revoked` or `account_deleted`
  without `released_at`) is shown as revoked by the provider, and the page offers unlink for it.
  Unlink releases it under the same step-up and writer rules; it cannot sign in, so `AC-5` does not
  count it. After that release the provider can be linked again.
- D-3 (decided). Unlink has a confirmation step on the provider page before the POST, as passkey
  removal does. The confirmation names the provider and states that it can no longer be used to sign
  in.
- D-8 (decided by the owner, 2026-11-23). Until the unlink writer (unit 2) passes `AC-3` to `AC-8`,
  the unlink control stays visible but genuinely disabled, both on the provider page and on the
  confirmation page, with a short translated reason beside it. It is not removed. Governance decides
  availability and sends it in the page props; the page does not hard-code it. The submission
  endpoint keeps refusing without a change, so a crafted request still changes nothing. Unit 2
  enables the control in the same change that delivers the writer.

Decided by the owner on 2026-11-23:

- D-4. Verify existing-account sign-in through each provider before exposing that provider's link
  control. A Rails fallback route returning unavailable cannot establish middleware availability.
  Record the target environment and verified account conditions before counting it in the removal
  inventory.
- D-5. Store the link attempt in the Base App RP database alongside `RpStepUpState`. The initiating
  RP session owns the attempt and revocation ends its eligibility.
- D-6. The link attempt expires ten minutes after issuance.
- D-7. Access returns the browser directly to a fixed Base App completion URL. The return only
  presents completion. A CSRF-protected same-origin POST in the initiating RP session commits the
  binding. The return protocol must preserve browser binding and keep references out of logs,
  referrers and browser history.

The owner approved the [storage and wire contract](contracts/settings-link-draft.md) and the
[browser start handoff](contracts/settings-link-start-handoff-draft.md) on 2026-11-23.

## Baseline observations (2026-11-23, Governance `ee7adee90` with uncommitted changes)

- Base App has only `GET /identity/social_identities` (status display), and the identity hub section
  shows the same status without links.
- `ClientExternalIdentity#release!` has one caller: withdrawal anonymization, which releases under
  the subject lock, records `unlinked`, then deletes the row.
- `ClientSocialAuditOutbox.record!` records `linked` and `unlinked` with the identity id as
  `operation_ref`; an identity is released at most once, so one `unlinked` event per binding is the
  receipt for `AC-7`.
- `AuthenticationCredentialInventory#common_client_social_login_methods` counts every active
  unreleased binding as a sign-in method; the passkey spec's unit 2 changes this through its `D-4`
  table. Unlink depends on that correction.
- `step_up_scope_catalog.rb` has no social scope; the former `social_link` / `social_unlink` scopes
  belonged to the removed Auth settings controllers.

## Plan

### Unlink (Governance only)

1. Provider page and routes (`AC-1`, `AC-2`): `show`, `edit` (confirmation) and `destroy` (unlink)
   under `/identity/social/:provider`, constrained to `google|apple`. Link directly from the
   identity hub and retire the intermediate App list. Register the provider paths in the step-up
   scope catalog and display the provider-revoked state (`D-2`).
2. Unlink writer (`AC-3` to `AC-8`): follow the passkey removal order. Refuse a caller-owned outer
   transaction; lock the Client, then the unreleased binding by `client_id` and `provider`; lock the
   RP binding and session and recheck them and the evidence `amr`; evaluate the corrected inventory
   excluding the binding; release it and record `unlinked` inside
   `ClientExternalIdentity.with_subject_lock`, as withdrawal anonymization does; commit the
   principal transaction while the RP locks are held. Includes the `unlinked` state migration and
   model change (`D-1`). Needs the passkey spec's unit 2 (inventory correction).

### Link (Governance and Access)

3. Governance attempt, two signed operations (working names `settings_social_link_admission`,
   `settings_social_link_candidate`) and the completion route (`AC-9`, `AC-11` to `AC-13`, `AC-15`).
   Mirror the passkey registration attempt: explicit states `issued` → `admitted` →
   `candidate_received` → `completed`, terminal `cancelled`, `expired`, `refused`; digests only, no
   raw references persisted; reference parameter names added to parameter filtering. Completion
   creates the binding inside `ClientExternalIdentity.with_subject_lock`, as sign-up enrollment
   does, and translates `RecordNotUnique` into the `AC-13` refusal. Needs `D-5`, `D-6`.
4. Access provider ceremony and submission (`AC-10`, `AC-14`), in the Access repository. Needs unit
   3 and `D-7`.
5. Expose the link control (`AC-16`) after units 3 and 4 pass. Needs `D-4`.
6. Documentation: step-up operation inventory, a link attempt transition inventory under
   `docs/mermaid/`, and the current-behavior sections of
   `docs/security/identity-resolution-and-credential-binding.md`.

Units 1 and 2 require no Access implementation changes. Unit 2 depends on the passkey credential
inventory correction in Governance.

## Implementation sequence for restoring Google and Apple

The provider pages, direct identity hub links, per-provider uniqueness and `unlinked` state are
already in place. The restoration milestone is an existing Base App Client who can link each
provider from its settings page, sign in with the linked provider, and unlink it safely. Social
sign-in is an Access dependency tracked here for sequencing. Its implementation remains outside this
settings spec. Social signup, provider notifications, Org and Com remain outside this milestone.

| Order | Owner                                        | Work to start                                                                                                                                                                                                                                                                                 | Completion evidence                                                                                                                                                                                                  |
| ----- | -------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1     | Governance, passkey unit 2                   | Implement the realm and Security Mode sign-in method table and correct the credential inventory using the live Access capabilities. Count only methods that are usable for the requested purpose.                                                                                             | Inventory tests cover the allowed and unavailable methods, live email eligibility, and the before/after removal decision.                                                                                            |
| 2     | Governance, social unit 2                    | Connect the existing confirmation submission to Step-Up and the protected unlink writer. Recheck the session and allowed evidence under lock, evaluate the inventory, and commit the release and audit together.                                                                              | AC-3 through AC-8 pass, including the freshness boundary, last-method refusal, replay, independent-connection races and session preservation. This stage can be delivered independently of the Access provider work. |
| 3     | Governance and Access, contract              | Confirm the existing Access entry routes and reusable provider adapters. Apply the approved D-4 through D-7 decisions and storage and wire contract. Specify the two signed exchanges and the browser completion contract, including their failure outcomes.                                  | Both repositories have the same approved exchange and return contract. The Access sign-in readiness decision is explicit.                                                                                            |
| 4     | Governance, social unit 3                    | Add the session-bound attempt, signed admission and candidate operations, and the CSRF-protected browser completion. Apply the Client and RP lock order, provider and subject uniqueness and receipt-backed retry.                                                                            | AC-9, AC-11 through AC-13 and AC-15 pass at Governance's public boundaries using provider-boundary fixtures. The settings control stays hidden.                                                                      |
| 5     | Access, social unit 4 and sign-in dependency | Implement the Google and Apple settings ceremony using the agreed handoff. Restore the existing-account sign-in entries in separately scoped Access work and verify that the accepted Security Mode rules still apply. Coordinate the active provider capability with Governance's inventory. | AC-10 and AC-14 pass for both providers. Existing-account sign-in uses only the verified active binding and refuses a released binding.                                                                              |
| 6     | Governance and Access, exposure              | Run the browser journey on both providers, then expose the link control and update current docs and transition inventories.                                                                                                                                                                   | AC-16 is satisfied. A test Client can hold both bindings, sign in using each, and unlink one while preserving the other and the existing session. Cancellation, replay and cross-session completion are refused.     |

Start with step 1. Review the Access code and draft the cross-repository contract in parallel where
the work is independent. Enable each settings link control after that provider's sign-in and full
management journey pass, as decided in D-4.

### Effort estimate

Allow 2–3 engineering days for inventory and unlink, 3–5 for the settings link contract and
implementation across both repositories, and 2–5 for Access sign-in restoration and integrated
verification. The total planning range is 7–13 engineering days. It assumes the retained provider
adapters and ceremony components can be reused and that the return contract is settled promptly.
Provider-side setup, external approval and deployment waiting time are outside the estimate.

## Verification

Exercise each criterion through its public entry point with success, refusal and authorization
cases; for limits, test just below, at and above.

- Pages: `google` and `apple` render; another segment is not found; linked, not linked and
  provider-revoked states render without subject data; an unauthenticated request follows the
  sign-in path.
- Unlink: evidence at `auth_time + 299` seconds succeeds and at `+ 300` is refused; evidence whose
  `amr` the Security Mode does not allow is refused; with Google and Apple both linked, unlinking
  Google leaves Apple active; unlink allowed when a verified email or passkey remains; unlink
  refused when the binding would be the last counted sign-in method (once social counts); a second
  unlink changes nothing; two concurrent unlinks commit one event (independent connections);
  revocation of the RP session before commit refuses it, and a commit that wins is followed by an
  effective revocation.
- Link: start refused without step-up and when a binding for the provider exists; completion refused
  for a subject bound to another Client, for the same Client's newer binding, for a mismatched
  provider, for an expired attempt, a revoked session and a different browser; concurrent
  completions create one binding; a lost acknowledgement finalizes from the receipt; Google and
  Apple linked to the same Client both succeed.
- Browser: provider page → step-up → unlink → provider page with a test account; the link flow only
  after Access support exists.

## Units 1 and 2 implementation results (2026-11-23)

| Criterion | Status and verification                                                                                                                                                                                                                                                                                                                                                                      |
| --------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| AC-1      | Passed. `BasePreferenceZenithIdentityTest` checks the direct hub destinations. `SocialControllerTest` covers both providers, all three states, private props, the return to the hub, retired paths, a non-provider path and sign-in redirection.                                                                                                                                             |
| AC-2      | The provider and confirmation pages now expose unlink for unreleased bindings. The previous D-8 unavailable rendering remains covered by `social_unlink.test.tsx`. The controller tests cover absent bindings and reads without Step-Up.                                                                                                                                                     |
| AC-3      | `SocialControllerTest` checks CSRF and the Step-Up redirect. `BaseAppSocialUnlinkOperationTest` submits a protected confirmation with installed evidence through HTTP and verifies refusal at 300 and 301 seconds and for a disallowed method.                                                                                                                                               |
| AC-4      | The distinct `unlinked` schema passed reconstruction and rollback checks. `BaseAppSocialUnlinkOperationTest` verifies one committed audit event and preservation of the other provider.                                                                                                                                                                                                      |
| AC-5      | An active provider requires a confirmed independent sign-in method while provider availability is unproven. Tests cover a verified email, a Passkey with and without its signed record, and refusal when neither path remains. Provider-specific inventory availability remains tied to D-4.                                                                                                 |
| AC-6      | Independent PostgreSQL connections demonstrate a single audit event under duplicate unlink and verify both RP-session revocation orders with lock waits. An independent link confirmation waits behind the unlink Client lock and then refuses the stale subject without a second write. A concurrent Passkey removal also waits and then refuses to delete the final usable sign-in method. |
| AC-7      | The operation test simulates loss of acknowledgement after a real commit and verifies the matching release and receipt. Repeats write no event, and another Client's session or expired evidence is refused.                                                                                                                                                                                 |
| AC-8      | A real unlink preserves the active RP session. The existing social authentication proof controller tests reject released bindings. The Base App browser test refuses a stale settings-link return after unlink and confirms that a new attempt can create a new binding row for the same subject. A cross-repository browser run with Access remains open.                                   |
| AC-16     | The current provider pages expose only status and, where a binding exists, the unlink confirmation. Link exposure awaits full verification of the link criteria and provider sign-in.                                                                                                                                                                                                        |

[Execution evidence](../../evidence/2026-11-23-base-app-social-provider-pages-Q8N4.md)

## Link implementation results (2026-11-23)

| Criterion | Status and verification                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| --------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| AC-9      | `SocialControllerTest` exercises the accepted Base App form, Step-Up redirect, same-browser preparation and signed, encrypted handoff. `RpSocialLinkIssuerTest` covers existing unreleased bindings and independent attempts.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| AC-10     | The signed API tests cover admission and replay. Access middleware tests cover both providers' PKCE, nonce and state, with a separate callback claim for settings. Both settings callbacks exercise code exchange, PKCE and local signed ID-token verification against substituted provider endpoints and test signing keys. Actual provider accounts remain unverified.                                                                                                                                                                                                                                                                                                                                                                                     |
| AC-11     | The signed API tests cover admission before candidate receipt and provider matching; the candidate does not activate a binding. Access operation tests verify provider match and that only the public flow handle returns to Base App. The live provider path is unverified.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| AC-12     | `BaseAppSocialLinkCompletionTest` exercises real same-session forms, both providers on one Client, and Google removal while Apple and the RP session stay active. It uses verified-claim fixtures and substitutes Step-Up evidence.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| AC-13     | The writer checks for an account that cannot sign in, a newer provider binding, and a reserved issuer and subject. The candidate exchange rejects a mismatch. The browser completion test verifies generic refusals for an issuer and subject reserved by another Client and a newer same-provider binding. The same browser test makes the Client ineligible for sign-in after rendering the confirmation and verifies that the POST refuses without committing a binding or event.                                                                                                                                                                                                                                                                         |
| AC-14     | The Access middleware tests cover both providers' cancellation, copied cookies, replay, and signed tokens with a mismatched nonce. A claimed callback with a provider verification error submits a terminal refusal without provider facts. The Base App browser tests cover a foreign browser, a different live RP session in the same browser, tokenless submission, completion at and after expiry, and a revoked session. Invalid state and foreign completion are rejected locally. Bound terminal GETs and confirmed terminal POST refusals redirect to the clean provider URL, which displays the recent attempt failure for that browser and session. Foreign or unrecognized returns still fail locally. The live provider journey remains pending. |
| AC-15     | `RpSocialLinkFinalizerTest` recovers after the principal commit succeeds and the RP acknowledgement fails. Browser form replay retains one binding and receipt per attempt. Two independent PostgreSQL connections wait on the same Client lock before both receive the completed result, with one binding and one receipt.                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| AC-16     | The provider-specific form and start POST share default-off availability flags. The flags have only been enabled in isolated tests. Existing-account sign-in through both providers, the cross-repository browser journey and the remaining acceptance coverage are required for production exposure.                                                                                                                                                                                                                                                                                                                                                                                                                                                        |

[Cross-repository implementation evidence](../../evidence/2026-11-23-social-link-start-handoff-Q4J7.md)

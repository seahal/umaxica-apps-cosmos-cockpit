# Base App Passkey Management

Status: accepted (revision 2, owner, 2026-11-23). Revision 2 refines `AC-1` to `AC-4` of the
accepted revision 1, adds detail, rename and removal (`AC-6` to `AC-12`), records decisions D-1 to
D-7, and adds [plan.md](plan.md). After an independent review, the owner accepted on the same day
the `amr` check in `AC-1` and `AC-7`, the resolution of D-2 and the corrected verification cases.
The directory keeps its revision 1 name so that existing references remain valid.

## Purpose

The owner requested passkey management from the signed-in Base App identity pages: list and detail
by the existing `ClientPasskey.public_id`, rename from the detail page, registration of an additional
passkey from the list after step-up, and removal from the detail page when the remaining
authentication methods satisfy the account's requirements.

The former implementation at `f56c805bc` depended on a shared root token (`ClientToken`) and on
Governance-local ceremonies. The current system has a Base App RP session per browser, OP-mediated
step-up evidence per RP session, and Access-owned credential ceremonies. Revision 2 keeps the
former design's safety properties and rebinds them to the current boundaries. [plan.md](plan.md)
maps each carried-forward property to its source.

## Scope

In scope, App realm only:

- Passkey list and detail pages, and rename from the detail page.
- Registration of an additional passkey by an owner who already has an account.
- Removal of one passkey from the detail page.
- Correction of the credential inventory that decides whether a removal is allowed.
- Reconciliation of `docs/security/step-up-operation-inventory.md` with the accepted step-up
  amendment.

Excluded: email, telephone and TOTP registration or removal; Org; sign-up and first-passkey
bootstrap; Security Mode changes; credential-compromise handling and session revocation; Activity
Log presentation; AWS configuration.

## Accepted decisions this change relies on

- Step-up evidence is one fact per RP session, reusable for every sensitive operation of that
  session until `auth_time + 300` seconds, and never consumed or bound to an operation or resource
  ([consolidation ADR amendment](../../adr/authentication-security-cycle-consolidation-2026-10-15.md),
  sections 2.3 and 2.4). Operation and target binding therefore belongs to each writer, not to the
  evidence.
- Each Client retains at most ten passkeys, and every registration writer uses
  `PasskeyRegistrationOperation` under the owner lock
  ([passkey limit ADR](../../adr/passkey-current-state-limit-and-chronicle-outbox.md)).
- `ADVANCED` keeps at least two active passkeys. Removal from two to one is refused. Adding or
  removing one passkey does not revoke existing sessions, and a removed passkey cannot authenticate
  again (consolidation ADR, sections 2.2 and 2.4).

## Acceptance

- AC-1 (revision 2). The passkey list links to the registration entry. Starting registration
  requires the current authenticated App RP session and valid step-up evidence whose methods
  (`amr`) the Client's current Security Mode allows under `BaseStepUpMethodPolicy`. It creates a
  short-lived registration attempt bound to the Client, the RP session and the browser. Starting is
  refused when retained passkeys plus unfinished attempts for the Client would exceed ten.
  Cancellation or failed step-up returns without creating a credential.
- AC-2 (revision 2). Access performs WebAuthn registration on the configured App Auth origin. The
  user handle is the Client's existing `webauthn_user_handle`, and the excluded credentials are the
  Client's retained passkeys; both reach Access only through a signed Governance response, never
  from the browser. The challenge is single-use and bound to the attempt. Challenge, origin, RP ID,
  user presence and user verification are checked before Access submits a result.
- AC-3 (revision 2). Governance accepts an Access result only through a signed, expiring
  server-to-server request that names the attempt and its Client. The result is stored as a
  candidate and is not usable for authentication. The candidate becomes a credential only when the
  browser holding the initiating RP session returns with the one-time result reference for that
  attempt. A sign-up result or a step-up result cannot complete the attempt, and completing the
  attempt creates no step-up evidence.
- AC-4 (revision 2). The passkey and its `passkey.registered.settings` audit event commit in one
  owner transaction through `PasskeyRegistrationOperation`, with the attempt reference as
  `operation_ref`. A replay, a concurrent duplicate or a retry after a lost acknowledgement returns
  the original outcome and cannot add a second credential or audit event. Capacity and credential
  uniqueness rules apply. An expired, revoked, cross-account, cross-session or mismatched attempt
  leaves the account unchanged.
- AC-5. Successful registration returns to the regional Base App passkey list. The new credential
  appears there and can be used through the existing App authentication path.
- AC-6. The detail and edit pages address a passkey by `ClientPasskey.public_id`. Each request
  resolves the owned passkey, authorizes it and checks step-up once. Another Client's passkey is not
  found. Rename keeps the current routes and step-up requirement, records
  `passkey.description_changed` only when the description actually changes, and refuses an empty or
  over-length name.
- AC-7. The detail page offers removal. Removal requires the current authenticated App RP session
  and step-up evidence, both rechecked against the live RP session when the removal commits. The
  evidence methods (`amr`) must be allowed by the Client's Security Mode at commit time, as the
  consolidation ADR section 2.2 amendment requires.
- AC-8. Removal is refused unless, after it, the account still satisfies every applicable rule:
  sign-in remains possible by a method that Access currently accepts for the account's realm and
  Security Mode, when sign-in was possible before; step-up remains possible by a method that
  `BaseStepUpMethodPolicy` allows for that Security Mode, when step-up was possible before; and an
  `ADVANCED` account keeps at least two active passkeys. A linked social identity whose sign-in
  route Access does not serve does not count as a sign-in method.
- AC-9. Concurrent removals, and a removal concurrent with a registration, for the same Client are
  serialized under the owner lock. No interleaving leaves the account below the AC-8 requirements.
- AC-10. The `passkey.removed` audit event and the physical deletion commit in one owner
  transaction. A lost acknowledgement is resolved from that audit record without a second deletion
  or audit event. A repeated request after success finds no passkey and changes nothing.
- AC-11. After a removal, existing sessions stay active and the removed passkey cannot
  authenticate. Step-up evidence obtained before the removal stays usable until its existing
  300-second deadline. Unfinished registration attempts stay open and are rechecked at their final
  commit.
- AC-12. `docs/security/step-up-operation-inventory.md` describes the session-wide, unconsumed
  step-up evidence of the accepted amendment, and no longer claims scope binding, resource binding,
  a fifteen-minute window or refusal of evidence from a removed authenticator for this surface.

## Decisions

The owner decided D-1 to D-7 on 2026-11-23.

- D-1 (decided). The final registration commit does not require unexpired step-up evidence. Step-up
  is checked when the attempt starts; the final commit rechecks the live RP session and the
  unexpired, unconsumed attempt. This avoids failing a registration because the 300-second window
  ended during the WebAuthn prompt.
- D-2 (decided, conditional; resolved 2026-11-23). Access would also match the browser to the OP
  session `sid` of the initiating RP session if it could read that OP browser session on the App
  Auth origin. It cannot: Access cookies are host-only (`app/values/core_cookie_options.rb` in
  Access), the OP cookie belongs to the Visa host, and the Auth `auth_sid` identifies an Auth
  ceremony. The AC-3 return-leg binding is therefore the sole browser binding. Adding a Visa-mediated
  proof would need a new decision.
- D-3 (decided). The attempt and candidate are stored in the Base App RP database, next to the RP
  session and in the same shape as `RpStepUpState`, so that session revocation ends the attempt.
- D-4 (decided). A Governance value object keyed by realm and Security Mode, mirroring
  `BaseStepUpMethodPolicy`, owns the table of sign-in methods that Access currently accepts for
  AC-8. The Access route state is recorded beside it until an API exposes it.
- D-5 (decided). A passkey name allows at most 32 characters after stripping surrounding
  whitespace, matching `ClientTotpCredential#title`. The current model has no limit; existing longer
  names stay readable, and a rename must satisfy the limit.
- D-6 (decided). An attempt lives for ten minutes. AC-1 counts only attempts that are neither
  completed, cancelled, refused nor expired.
- D-7 (decided). Removal does not invalidate step-up evidence or unfinished registration attempts,
  as stated in AC-11. The former removal path invalidated both; the amendment removed the
  requirement that the step-up credential remain usable.

## Dependencies and current observations

Observed on 2026-11-23 in the working tree of Governance `ee7adee90` and Access `72009fae`, both with
uncommitted changes:

- `require_step_up!` on a Base RP session checks only the presence of evidence;
  `ClientPasskeyPolicy#management_requirement` is unreachable there and raises
  `AccessOpDataUnavailableError` when called.
- `AuthenticationCredentialInventory` counts active social identities as sign-in methods. The
  Google and Apple Rails fallback routes return unavailable, but Access OAuth middleware can handle
  login before Rails when enabled and configured. Availability for the target environment and
  account must be established under D-4.
- `AuthMethodGuard.can_remove_passkey?` has no caller, and its `ADVANCED` count ignores `discard_at`.
- `PasskeyRegistrationOperation` does not consult an existing `operation_ref` receipt.
- The Access routes under `verification/registration` return 503. No Access settings passkey route
  exists. `ClientAuthApiRequestVerifier` has no settings registration operation; its
  `registration_credential` operation requires sign-up fields and must not be reused.
- `CredentialSecurityTransition` always raises; this change does not call it.

Access work happens in its own repository and needs the contract in [plan.md](plan.md). The list
must not expose the registration entry until both sides pass AC-1 to AC-5.

## Verification

Exercise behavior through the owning public entry points. Each criterion needs success, refusal
and authorization cases; boundaries use the values just below, at and above each limit.

- Rename: own passkey succeeds with one audit event; unchanged name writes none; another Client's
  passkey is not found; evidence at `auth_time + 299` seconds succeeds and at `+ 300` is refused;
  an empty name is refused; names of 31 and 32 characters succeed and 33 is refused.
- Removal: `NORMAL` with one passkey and a verified email is allowed; `NORMAL` with one passkey, a
  linked Google identity and TOTP, and no email or Secret, is refused (the Google identity must not
  count as sign-in); one passkey with only TOTP and no email or Secret is refused; `ADVANCED` from
  three to two is allowed and from two to one is refused; in `ADVANCED` with three passkeys, two
  concurrent removals commit exactly one; evidence whose `amr` the current Security Mode does not
  allow is refused; another Client's passkey, a revoked RP session and expired evidence are refused.
- Registration start (AC-1): starting without step-up is refused; nine retained passkeys allow one
  start and ten refuse it; with nine retained passkeys and no unfinished attempt, two concurrent
  starts create exactly one attempt.
- Registration completion (AC-3, AC-4): wrong challenge, wrong origin, replayed candidate, another
  Client, another RP session, expired attempt and revoked session are refused; two concurrent
  completions of the same attempt commit one credential and return the same outcome to both; a
  resubmitted identical candidate receives the same result reference; a retry after a lost
  acknowledgement, including one after the attempt deadline, returns the same credential with one
  audit event; completion creates no step-up evidence.
- Revocation races (AC-4, AC-9): for both registration completion and removal, an initiating RP
  session revoked before the commit refuses it, and a commit that wins the race is followed by an
  effective revocation. Each order is exercised with independent connections.
- Browser: the list → step-up → Access registration → list flow with a test authenticator, using an
  existing passkey or TOTP for the delivery-free step-up.

Cross-database ordering and lock contention need independent-connection tests, following
[lock-order inventory](../op-mediated-step-up/contracts/lock-order-inventory.md). A passing
ordinary test is not proof against deadlock.

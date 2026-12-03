# Base App TOTP Management

Status: implementing. The owner accepted this spec on 2026-12-03 (addition of a second TOTP and
removal of a TOTP).

## Purpose

A signed-in App client can register an authenticator app (TOTP) from the verification page only
while no Step-Up method exists, through the
[first Step-Up method flow](../base-app-first-step-up-method/spec.md). After that the TOTP list
shows "認証アプリを追加できません", and `TotpsController#destroy` always answers unavailable. The
owner asked on 2026-12-03 that a client can add further TOTPs and remove a TOTP from the Base App
identity pages.

## Scope

In scope, App realm only:

- Registration of an additional TOTP from `/identity/totps` after Step-Up.
- Removal of one TOTP from its detail page.
- The return path when a completion fails, so that a failed completion cannot be finished later by a
  new attempt without a fresh code (see the observation below).

Excluded: Org and Com; sign-in MFA; TOTP recovery or reactivation of a revoked credential; Security
Mode changes; email, telephone and passkey management; the first-method flow except where AC-9
changes its retry behavior.

## Accepted decisions this change relies on

- [App TOTP credential lifecycle](../../adr/app-totp-credential-lifecycle.md): at most two
  slot-consuming credentials (`ACTIVE`, `INACTIVE`) per Client, checked under the Client lock in
  `ClientTotpCredential.create_for_user!`; `DELETED` releases its slot; `REVOKED` is terminal and
  never revived; the five-failure revocation.
- Step-Up evidence is one fact per RP session, reusable until `auth_time + 300` seconds and never
  consumed
  ([consolidation ADR](../../adr/authentication-security-cycle-consolidation-2026-10-15.md),
  sections 2.3 and 2.4).
- Access owns credential ceremonies; Base commits the credential
  ([first-method spec](../base-app-first-step-up-method/spec.md),
  [passkey management spec](../base-app-passkey-addition/spec.md)).

## Owner decisions (2026-12-03)

- D-1: Removal is allowed only when the account keeps a usable Step-Up method afterwards (another
  TOTP, a passkey, or a verified email allowed by `BaseStepUpMethodPolicy`). The last method cannot
  be removed.
- D-2: The registration limit follows the accepted lifecycle ADR: two slot-consuming TOTPs. No new
  limit is introduced.

## Acceptance

- AC-1 (revised 2026-12-03): The TOTP list shows the add entry in Normal mode when the client is
  eligible for first-method bootstrap, or when a Step-Up method is available and fewer than two
  slot-consuming TOTPs remain. The list does not require fresh Step-Up evidence. Opening
  `/identity/totp/enrollment/new` requires Step-Up unless the client is in first-method bootstrap.
  Advanced mode, a full slot count, or no available Step-Up method outside bootstrap shows an
  unavailable message. The slot-limit and Advanced messages use the TOTP add-unavailable copy. No
  available method outside bootstrap uses the cause-specific Step-Up message. The first-method flow
  keeps serving clients without any Step-Up method.
- AC-2: Starting registration creates a short-lived attempt (ten minutes) bound to the Client, the
  RP session, the browser and the method `totp`. Starting is refused when slot-consuming TOTPs plus
  unfinished attempts would exceed two. Cancellation returns to the TOTP list without a credential.
- AC-3: Access generates the seed and shows it once; the attempt reaches `verified` only when a
  six-digit code verifies against that seed at the current time. Five wrong codes end the attempt.
  An attempt never reaches `verified` without a code entered for that attempt's seed.
- AC-4 (revised 2026-12-03 during implementation; owner confirmation pending): Governance accepts
  the Access result only through a signed, expiring server-to-server request naming the attempt and
  its Client. Each attempt records an immutable `purpose` (`first_method` or `addition`) when Base
  issues it, so a first-method result cannot complete an addition attempt and the reverse. The
  Access ceremony and its `first_totp_candidate` operation are reused unchanged; the original text
  asked for a distinct operation. A sign-up or Step-Up result cannot complete this attempt, and
  completion creates no Step-Up evidence.
- AC-5: Completion commits through `ClientTotpCredential.create_for_user!` under the Client lock
  with the attempt as `operation_ref`. The slot limit is rechecked at commit. A replay, a concurrent
  duplicate or a retry after a lost acknowledgement returns the original outcome and cannot add a
  second credential. Completion rechecks the live RP session but not Step-Up freshness.
- AC-6: Success returns to the regional TOTP list, where the new credential appears and can be used
  for Step-Up.
- AC-7: The detail page offers removal. Removal requires the live App RP session and Step-Up
  evidence rechecked at commit. It is refused unless D-1 holds after the removal. Removal sets the
  credential to `DELETED` (releasing its slot). A `REVOKED` credential stays as it is, because the
  lifecycle ADR makes `REVOKED` terminal; it holds no slot. Another Client's credential is not
  found.
- AC-8: Concurrent removals, and removal concurrent with registration, are serialized under the
  Client lock; no interleaving leaves the account without a Step-Up method. A repeated removal after
  success changes nothing.
- AC-9: A completion that fails at the Base return leg (for example a CSRF or session failure)
  leaves the attempt incomplete. A later start in the same browser must not return to `verified`
  without a new code: either the original completion is retried within the attempt lifetime from the
  same page, or a new attempt with a new seed is issued. This also applies to the first-method flow.

## Observation behind AC-9

On 2026-12-03 a first TOTP was registered without a code on the second try. Access logs show the
first attempt verified a code, then the Base completion POST failed twice with
`InvalidCrossOriginRequest` (`Referrer-Policy: no-referrer` produced `Origin: null`). On retry,
`RpFirstMethodEnrollment.issue` returned the still-open attempt reference, Access found its
enrollment already `submitted`, and `confirm_code!` returned `:ready` for any input. The credential
holds the first attempt's seed. The referrer policy was changed to `same-origin` in
`Base::App::Identity::FirstEnrollments::BaseController` the same day.

## Current observations

Observed on 2026-12-03 at Cockpit `3ba548cd1` and Access `5a802c056`:

- `TotpsController#new`/`#create` call `first_method_resource_addition` only; `#destroy` renders
  credential-unavailable.
- `AuthMethodGuard.can_remove_totp?` exists and checks `preserves_required_capabilities?`; it has no
  caller.
- `docs/security/step-up-operation-inventory.md` lists removed `identity_totp_enrollment_*`
  operations as owners.
- Access serves only the first-method TOTP registration
  (`Auth::App::Verification::Registration::TotpsController`).

## Verification

- Start: no evidence refused; evidence at `auth_time + 299` accepted and `+ 300` refused; zero and
  one slot-consuming TOTPs allow a start, two refuse it; one TOTP plus one open attempt refuses a
  second start; `INACTIVE` counts, `DELETED`, `REVOKED` and `NOTHING` do not.
- Completion: wrong, missing and reused codes refused; first-method result, another Client, another
  RP session, another browser, expired attempt and revoked session refused; two concurrent
  completions commit one credential; a lost acknowledgement retry returns the same credential.
- AC-9: completion POST failure then a new start never yields `verified` without a new code, for
  both this flow and the first-method flow.
- Removal: TOTP plus passkey allowed; TOTP plus second TOTP allowed; only TOTP refused; TOTP plus
  verified email allowed only when the Security Mode allows email Step-Up; two concurrent removals
  of the last two TOTPs commit exactly one; another Client's credential not found.
- Browser: list → Step-Up → Access registration → list with a generated code; detail → remove.

## Implementation notes (2026-12-03)

- `client_first_method_enrollments.purpose` (NOT NULL, check `first_method_purpose`) distinguishes
  the two flows. An addition is eligible only when first-method bootstrap is not.
- Both purposes use `/identity/totp/enrollment` and `/identity/totp/enrollment/completion`.
  `/identity/first_enrollments` is retired.
- `RpFirstMethodEnrollment.issue` reuses only `issued` or `admitted` attempts (AC-9).
- `BaseAppTotpRemoval` sets `DELETED` under the Client lock after rechecking the RP session and
  Step-Up evidence; `AuthMethodGuard.can_remove_totp?` decides D-1.
- No TOTP removal audit record exists; the passkey flow has one. This is a remaining gap.

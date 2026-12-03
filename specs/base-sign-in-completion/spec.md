# Base App and Org sign-in completion

Status: verified

The accepted behavior comes from the
[November 30 owner decisions](../../docs/backlog/2026-11-22-base-app-sign-in-completion.md) and the
Phase 2 implementation request. The owner approved the original persisted and wire formats, the App
two and Org one capacity limits, deadline recovery, and browser-bound Visa Cookie delivery. The
owner also approved the ordinary credential and one-time Cookie delivery shapes. Preserve Phase 1
routes, settings ownership, Display Snapshot, existing email unsubscribe and the retained evidence.
Base Com stays outside Phase 2. The
[verification record](../../evidence/2026-11-30-base-sign-in-completion-P2V1.md) records the checked
worktrees, request boundaries, and repository-wide results. The coordinated rollout flag remains
off.

## Approved data shapes

Before this cutover, Visa finalizes an admitted result into a live Visa root and an ordinary
authorization code. The Base callback redeems that code and issues a local RP session. There is no
durable pending completion record or restricted cross-service exchange for review.

| Owner                                  | Before                                                                                     | Proposed after                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| -------------------------------------- | ------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Access App or Org OAuth database       | Existing realm-local admission, authorization transaction, and active root session records | Add `base_sign_in_reservations(id, public_id, authorization_transaction_id, client_id, subject_ref, browser_binding_digest, sender_thumbprint, authentication_evidence_id, state, deadline_at, revision, timestamps)` and `base_sign_in_activations(reservation_id, completion_id, root_session_id, activated_at)`. Reservation public ID and parent transaction binding are unique. Activation is unique per reservation and completion ID. Add `base_sign_in_prior_revocations(reservation_id, prior_root_session_id)` with the pair unique. |
| Governance Base App or Org RP database | Existing RP login attempt and ordinary RP session records                                  | Add `base_sign_in_completions(id, public_id, login_attempt_id, reservation_public_id, subject_ref, browser_reference_digest, state, deadline_at, revision, timestamps)` and `base_sign_in_staging(completion_id, review_values, selection, timestamps)`. Completion is unique per login attempt and Visa reservation. Staging is unique per completion. Add `base_sign_in_completion_receipts(completion_id, rp_session_id, committed_at)` with both references unique.                                                                        |
| Governance App or Org account database | Account Experience sparse `explicit_values`                                                | Keep Phase 1 Experience rows. Add an initialization disposition keyed once per verified account registration receipt, with `actor_id`, disposition `applied` or `skipped`, and timestamp. Add a receipt child with the original Experience reference digest and exact host at verified App H1 registration start, only when the reference resolves as active.                                                                                                                                                                                  |

Use required non-null fields for each row's own lifecycle. Represent optional one-time relationships
by the presence of a uniquely keyed child record. Reservation states are `pending`, `activated`,
`cancelled`, and `expired`. Base completion states are `review`, `selection`, `activating`,
`completed`, `cancelled`, and `expired`. An explicit `activating` state distinguishes an uncertain
Visa outcome from a denied outcome. Persist a separate completion receipt linking the Base
completion to its one issued RP session. Use one named transition writer per owner and a closed set
of legal edges. Keep audit records limited to transition references and prior-revocation references.
Clear staging at terminal disposition and keep its contents and browser credentials out of audit
data.

The owning database supplies time. Derive the absolute deadline once from the original bound sign-in
curfew and any applicable shorter bound. Validate `now < deadline_at` at every advance. A short
callback delivery proof must be redeemed before its own expiry. Its use does not establish a new
deadline.

Proposed staging sample:

```json
{
  "review_values": {
    "theme": { "account": "system", "browser": "dark", "decision": "adopt" }
  },
  "selection": ["avatar-public-id", "persona-public-id", "organization-public-id", "unit-public-id"]
}
```

The example tuple positions identify the authoritative App combination. Org reuses its authorized
account, organization, and unit combination. Exact choice representations must reuse the Selector's
existing scope vocabulary and support its applicable no-scope states explicitly. Review choices are
`keep`, `adopt`, and an all-items `skip`; keys vary with the current difference set, so review
values use a keyed object. Account and Browser Experience rows supply explicit values. A change to
an approved field after review requires revalidation before activation. The request cannot supply
the saved values. At the final account write, lock that account's record and compare every staged
field with its reviewed value. If an intervening manual edit changed a staged field, discard the
staged batch and preserve the newer edit. For registration, an existing Account Experience row,
including an explicitly reset empty row, prevents initialization.

## Approved browser and protocol shapes

Before: there is no Base pending cookie and ordinary code redemption requires an active Visa
session. After: each Base host issues `__Host-sign-in-pending=<opaque random reference>` with
Secure, HttpOnly, Path=/, SameSite=Lax and no Domain, expiring by the immutable deadline. Store only
its digest. The completed callback and original Base browser proof bind issuance to the pending
completion. Possession is accepted only by the fixed pending routes. Reject a wrong realm, browser,
subject, authorization result, attempt, or revision. Require existing Rails forgery protection on
mutations and no-store on pending responses.

Proposed Class A Base resources under a `sign/in` namespace are a singular `review` (`edit`,
`update`), `selection` (`edit`, `update`), and `completion` (`create`, `destroy`). The callback
redirects into the verified review or selection step. Adopting a reviewed region merges only the
explicitly adopted fields into Account Experience. Unlike a Phase 1 region edit, review does not
clear existing explicit language, date format, time format, or currency. Those values change only if
individually adopted.

Review submission takes selected field names with keep or adopt decisions and an explicit skip
operation. Completion takes the reviewed revision. It re-resolves eligibility on the server before
attempting activation. Ordinary Selector and Switcher retain their established authority outside the
pending flow. The pending read can reuse the realm-local Selector candidate authority with its
verified principal and no RP session. It must not run the existing provisioning writer on GET. The
proposal uses an explicit CSRF-protected pending POST for any eligible first-registration bootstrap
and reuses its existing idempotent, actor-locked provisioning authority. The candidate list
refreshes after provisioning.

Proposed Visa resources under an `oauth/base_sign_in` namespace are a singular `reservation`
(`create`), `activation` (`create`, `show`), `cancellation` (`create`), and `disposition`
(`create`). They use existing FAPI client identity, PKCE, and sender constraints as appropriate.
Base reports the durable committed or expired disposition to Visa through the same authenticated
Base client boundary. This avoids a new inbound service identity on Base. Use a separate
purpose-bound handoff and redemption for the pending result. The standard OAuth token endpoint
continues to require an active root for ordinary grant issuance. The pending redemption and
activation decision use these response fields. The successful activation response also carries the
ordinary credentials documented below:

```json
{"reservation":"opaque-reference","subject":"verified-subject","deadline_at":"2026-11-30T01:30:00Z","revision":0}
{"reservation":"opaque-reference","completion":"idempotency-reference","outcome":"activated","evidence":"signed-activation-proof"}
```

The reservation is a locator scoped to the verified Base client and result. It supplies no browser
credential. The activation decision is committed under Visa's per-subject admission lock and can be
retrieved idempotently by that Base client for the same completion. If cancellation won, the
authenticated activation POST instead returns the matched reservation and requested completion
references with `outcome: "cancelled"` and no credentials. Either confirmed Visa cancellation
response closes any still-nonterminal Base attempt under its writer lock, independent of a
concurrently advanced Base revision. A terminal Base decision is preserved. Request examples for
activation and cancellation:

```json
{"reservation":"opaque-reference","completion":"idempotency-reference","revision":0}
{"reservation":"opaque-reference","revision":0}
{"reservation":"opaque-reference","completion":"idempotency-reference","base_outcome":"committed","receipt":"completion-receipt-reference"}
```

The activation proof is a signed assertion with purpose `base-sign-in-activation+jwt`. Required
claims are the Visa issuer, Base client audience, subject, reservation and completion references,
committed Visa session reference, original authentication time, sender thumbprint, issuance time,
expiry and unique proof ID. The expiry is bounded by the original sign-in deadline. JWT timestamps
have one-second resolution. When the original deadline falls in the same Unix second as the
activation decision, Visa refuses new issuance because a proof with a future integral expiry cannot
be issued. The proof identifies the exact ordinary Visa grant for Base issuance and grants no
ordinary OAuth or browser access. The separate reconciliation read can return durable disposition
after expiry without issuing a fresh activation proof. Visa host-only browser credentials require a
separate one-time, browser-bound continuation on Visa if the user is to retain the current Visa SSO
experience. Base cannot set Visa's host-only cookies. The continuation uses a read-only Visa page
followed by a CSRF-protected Visa POST. That POST checks the original browser binding and the
authenticated Base completion receipt before delivering the already committed Visa session's
cookies. It consumes its own one-time reference and grants no session on a GET. Visa redirects to
the configured same-realm Base `/sign/in/arrival` after POST. Base resolves the saved return path
through the receipt for the exact current ordinary RP session. The Base redirect may carry an opaque
delivery locator with no standalone authority. Visa requires the original browser binding and a
valid delivery deadline. A missed delivery does not undo a committed Base sign-in.

## Commit, expiry, and recovery

| Point                                                                  | Required disposition                                                                                                                                                                                           |
| ---------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Before successful callback redemption                                  | Normal routes remain unavailable. No Visa or Base ordinary session is usable from the pending evidence.                                                                                                        |
| Review and selection                                                   | Recheck the attempt and deadline. Save only staging. Review skips directly to selection when there are no differing explicit values on both sides. Keep Browser Experience and Consent untouched.              |
| Visa activation, cancellation, or expiry race                          | One transition wins under the same subject admission lock. Count every non-expired reservation and active Visa root. Late jobs can reconcile expired rows and cannot consume capacity or expire the winner.    |
| Visa reply lost before Base commit                                     | Retrieve the durable Visa decision with the same client and completion ID. Never activate a second root. Use the deadline and orphan-session handling below.                                                   |
| Base RP issuance commits                                               | Bind exactly one Base RP session and selected context to the completion. Invalidate the pending credential and clear its Cookie. A replay must not be able to mint or retrieve an ordinary browser credential. |
| Account Experience or Snapshot update fails after both sessions commit | Keep sign-in complete. Discard staging, report an observable outcome, and retain access to the ordinary Experience settings.                                                                                   |
| Cancellation or expiry wins                                            | Retain a non-usable attempt and prior-revocation references, clear staging, prevent Base issuance, and release the Visa reservation.                                                                           |

Approved deadline recovery rule: Visa activation committed before the deadline remains the
authoritative decision. Base can issue only before the immutable deadline. A committed Base receipt
is never rolled back by a late retry. If Visa has activated and no Base issuance committed by the
deadline, a reconciliation protocol must account for the orphan without authorizing new Base
issuance from an expired proof. Reconciliation requires a durable, authenticated Base disposition. A
Base expiry writer locks its completion and records either the existing committed receipt or an
expired tombstone proving local issuance cannot still commit. Visa preserves an activated root when
Base confirms a committed receipt. It may revoke only the newly activated root when Base confirms an
expired tombstone. An unavailable Base is an unknown outcome. Absence of an acknowledgement cannot
authorize compensation.

Use short explicit schema additions in each owner, deploy readers before issuers, and enable the new
path together for the registered Base App and Org clients. Keep other clients on their current
protocol. Rollback stops new pending admissions and drains or reconciles attempts before disabling
their protocol. Retain historical tables and audit.

## Acceptance

- AC-1: Pending cannot authenticate a regular Base route, Visa SSO, or ordinary token use.
- AC-2: Both owners reject exactly at the deadline, never extend it, and refuse cross-realm or
  cross-browser use. Expired reservations stop counting before the cleanup job runs.
- AC-3: Concurrent completion, cancellation, expiry, and repeated job execution produce one Visa
  winner, at most one Base RP session, and no credential replay.
- AC-4: Registration initializes from verified explicit originating-browser values at most once.
  Missing or mismatched evidence leaves Account Experience unset. Late retries never overwrite
  manual changes. Existing accounts use explicit-to-explicit difference review.
- AC-5: Diff-free attempts skip review. Review does not mutate either store. Selection revalidates
  the exact eligible combination. Account application preserves Browser Experience.
- AC-6: Step 3 failure keeps authentication complete and clears staging. Tests cover the lost
  response and partially committed cases at the actual caller boundaries.
- AC-7: App and Org pass request, race, and persistence checks and locale parity. Record the actual
  checks for both repositories and preserve Phase 1 contract tests.

## Verification at the public boundaries

| Acceptance | Exercise and observe                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| AC-1, AC-2 | Complete the Visa ceremony and follow the Base callback. Retry an ordinary token exchange, SSO, and protected Base navigation with only pending evidence. Verify refusal and absence of ordinary session Cookies. For each owner, advance one clock tick before, exactly at, and one tick after the deadline. Repeat with an expired parent, a different browser, and the opposite realm. Check that the deadline and previously held credentials retain their original values. |
| AC-2, AC-3 | Submit competing admissions for a subject with one slot available. Run activation and cancellation in both lock orders, including a delayed expiry job and duplicate job execution. Assert admission count on the writer, the single winning transition, and the count of ordinary Visa and Base sessions.                                                                                                                                                                      |
| AC-3, AC-6 | Lose the response after Visa commits, then query the same authenticated activation decision. Separately lose Base's completion acknowledgement and prove that Visa preserves the committed session. When Base reaches the deadline without issuance, verify its authenticated expired disposition before Visa compensates. Repeat with the disposition service unavailable and assert that no compensation or additional issuance occurs.                                       |
| AC-4, AC-5 | Follow a new App registration through Base completion with a verified original reference. Repeat with no reference and with a wrong browser. Retry after a manual edit and after an explicit reset. For both realms, submit equal, differing, one-sided, and derived values. Verify the review and Selector responses and compare both stored Experience records and browser Cookie state before and after completion.                                                          |
| AC-5, AC-6 | Change candidate eligibility after rendering the Selector and before confirmation. Separately write a conflicting account field after review or fail the Experience write after both session commits. Verify that invalid selection cannot activate Visa, and that a post-commit Experience failure preserves ordinary sign-in while clearing staging.                                                                                                                          |

Use isolated test data, controlled owner clocks, and deterministic transaction synchronization.
Inject failures at the inter-service transport and account-write boundaries while exercising the
real admission, transition, and session issuance code. Record the focused and broader verification
results from each owning repository.

## Confirmed policy and rollout

- Count active Visa sessions and unexpired reservations under the per-subject lock. Use a capacity
  of two on App and one on Org as established by Access's accepted ADR.
- Base must not issue after the immutable deadline. Visa compensates only when Base reports the
  durable expired tombstone. After committed Base issuance, Visa delivers its own Cookie on a
  browser-bound, one-time POST.
- App initialization requires current originating-browser registration evidence. Org has no
  equivalent current Governance registration receipt, so its existing accounts use review and its
  current Avatar-optional selection authority.
- Governance and Access use the coordinated `base_sign_in_completion_available` rollout flag. Leave
  it off until ordinary activation credentials and the cross-service handoff pass acceptance. The
  current protocol continues while the flag is off. The pending protocol accepts only its own
  callback code format when enabled.

## Ordinary credential and Cookie delivery

The approved activation response contains a scoped assertion and a durable decision. Current Base
renewal requires an ordinary Access grant and its refresh credential. Session status and logout
identify that grant by its public identifier. A root-session identifier alone cannot satisfy those
checks. Ordinary token code redemption is single use, so retrying a lost ordinary credential
response through that endpoint would not work.

Before:
`{"reservation":"opaque-reference","completion":"completion-reference","outcome":"activated","evidence":"signed-activation-proof"}`.

Approved after:
`{"reservation":"opaque-reference","completion":"completion-reference","outcome":"activated","evidence":"signed-activation-proof","id_token":"signed-oidc-token","refresh_token":"opaque-refresh-token","refresh_token_expires_in":86400}`.

Visa's ordinary issuance authority supplies the ID and refresh tokens and the persisted refresh
expiration. Derive the relative lifetime from that expiration on each response, including an
authenticated retry. The grant and refresh credential remain the same. Visa may sign a fresh
short-lived ID token for the same grant if its initial ID token has expired while the pending
deadline still permits Base issuance. Recovery requires the matching authenticated Base client and
DPoP sender plus an unexpired activation. Pending requests never receive these fields. Persist the
issued material encrypted in the owning realm's
`base_sign_in_activation_credentials(activation_id, grant_ref, encrypted_credentials, expires_at)`
row, unique per activation, with the immutable activation deadline as its expiry. The Visa expiry
sweep removes expired encrypted credential material while retaining the durable activation and
disposition records. The retained protocol receipt identifies the exact issued subject and grant. It
carries no ordinary credential values in audit. Root, grant, and delivery receipt issuance commit
under the subject lock.

Browser Cookie delivery storage before: none. Approved after, separately in each realm:
`base_sign_in_cookie_deliveries(activation_id, locator_digest, deadline_at)` with unique activation
and locator and `base_sign_in_cookie_delivery_consumptions(delivery_id, consumed_at)` with unique
delivery. The activation foreign key identifies the Visa owner, the expiry comes from the
activation's immutable deadline, and Visa's database clock records consumption. Visa generates the
locator from the activation reference and a realm-scoped keyed derivation, and persists its digest.
This allows a duplicate committed disposition to reconstruct the same locator within the deadline
without storing the raw locator in audit.

Committed disposition before: `{"outcome":"committed"}`. Approved after:
`{"outcome":"committed","delivery":"/sign/in/session_delivery?reference=opaque-locator"}`. Base
resolves this relative route on the configured Visa origin. Expired dispositions retain their
existing shape. The locator carries no standalone authority. Consume the delivery only on Visa's
CSRF-protected POST with the original browser proof and exact committed Base receipt. Data already
issued to a committed Visa session is never reissued by a replayed POST.

These are additive per-realm tables with no historical backfill. The Base FAPI client consumes the
additional successful response fields under coordinated rollout. The normal token endpoint retains
its existing one-shot contract. The owner approved these additional persisted and wire shapes on
2026-11-30.

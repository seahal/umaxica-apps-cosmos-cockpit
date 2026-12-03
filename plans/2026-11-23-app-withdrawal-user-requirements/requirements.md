# App Client withdrawal: user-facing requirements (draft)

Status: proposed, for owner review. This draft does not amend any accepted document. It lists the
amendments it would need in [Required amendments](#required-amendments-to-accepted-documents).

Scope: self-service withdrawal of an app Client, from Base preparation through Exit and final
withdrawal. Out of scope: operator and support screens and operations, Org Operator departure, Com,
and the move of email unsubscribe to Exit (tracked in
[the unsubscribe backlog](../backlog/2026-11-03-promotional-email-unsubscribe-redesign.md)).

Related documents:

- [Accepted spec](../../specs/client-withdrawal-exit/spec.md) (AC-1 to AC-5)
- [Exit implementation plan](../2026-11-22-exit-withdrawal/implementation-plan.md) and its
  [sources](../2026-11-22-exit-withdrawal/sources/README.md)
- [Owned-resource ADR](../../adr/client-withdrawal-identity-closure-after-owned-resource-deletion.md)
- [Deadline snapshot ADR](../../adr/app-com-withdrawal-deadline-snapshot.md)
- [Checklist and recovery backlog](../backlog/2026-11-23-app-withdrawal-checklist-and-recovery.md)
- [Entry gaps and `/withdrawal` route backlog](../backlog/2026-11-06-withdrawal-and-recovery-entry-gaps.md)
- [Access proof contract draft](../../docs/security/exit-access-proof-contract.md)

## Terms

| Term in this draft | Meaning | Term in accepted documents |
| --- | --- | --- |
| Preparation | Client has started withdrawal; Base stays fully usable | Preparation (`REQUESTED` flow) |
| Pre-withdrawal (pre) | Reversible state entered by explicit confirmation; Base stops, Exit opens | "Withdrawal confirmation", "confirmed deactivation" |
| Pre entry time | Database-clock time of entering pre | `confirmed_at` |
| Cutoff | Pre entry time + 2,678,400 s | `access_deadline_at` (744 h) |
| Leaving pre | Self-service cancellation of pre from Exit | "Recovery" |
| Final withdrawal | Irreversible closure of the Identity, early or at the cutoff | "Termination" (early), purge eligibility (cutoff) |
| Base re-login time | Time from which Base sign-in is accepted again after leaving pre | (new) |

User-facing copy must use "start the grace period" for entering pre and "finalize withdrawal" for
final withdrawal, and must never call entering pre "withdrawal complete".

## Current implementation compared with this draft

Observed in the working tree on 2026-11-23 (source reading only; nothing was run). The
implementation is paused and incomplete.

| Area | Current code | This draft |
| --- | --- | --- |
| Base routes | `/identity/withdrawal` with `new`, `checklist`, `confirmation`, `start`, `confirm`, `cancel` (`config/routes/base.rb`) | Same steps; the `/withdrawal` move stays under the route backlog |
| Checklist | `ClientWithdrawalChecklistQuery`: available Avatars and pending transfers only | Adds owned Personas and Organizations per ADR decision 4 and 10, and billing |
| Checklist outcome | Boolean per item, no reason or resolution link | Status, reason and resolution link per item |
| Entry into pre | `WithdrawalLifecycle.suspend!` rechecks the checklist under the Client lock | Same, with the full checklist and fail-closed on undeterminable checks |
| Cutoff | `ClientWithdrawalConfirmation::ACCESS_WINDOW_SECONDS = 744 h` from `confirmed_at` | Same value (2,678,400 s) |
| Recovery timing | `recovery_available_at = confirmed_at + 1 h`; recovery refused before it | Leaving pre is allowed immediately; the delay applies after leaving pre, before Base re-login |
| Early termination | `early_termination_available_at = confirmed_at + 7 days` | Same boundary, inclusive at 7 days |
| Exit session lifetime | `ClientExitSession::LIFETIME_SECONDS = 30 min` | 15 min, or the cutoff if earlier (also the plan's value) |
| Exit root | `roots#show` renders an unavailable page with 503 | No homepage; Exit begins at its sign-in start |
| Exit sign-out | Redirects to the Exit root | Redirects to the Exit sign-in start |
| Exit sign-in | No proof exchange; Access side not implemented | Auth-verified, single-use, purpose-bound proof |
| Action reauthentication | Recovery and termination use the Exit session only | Fresh action-specific Auth proof for each |
| Finalization at cutoff | No deadline job; `RetentionPurgeJob` exists for purge | Solid Queue job, cutoff enforced independently of job timing |
| Recovery notification | None found | Notify through an available registered contact; failure does not undo |
| Billing | `Base::App::BillingsController#index` renders a placeholder | No authoritative billing source exists |

## Screen flow

```mermaid
flowchart TD
  D[Umaxica Docs] -->|start withdrawal| B1[Base: start]
  D -->|sign in to Exit| E1[Exit: sign-in start]
  B1 -->|step-up, start| B2[Base: checklist]
  B2 -->|all satisfied| B3[Base: enter grace period confirmation]
  B2 -->|resolution link| R[Base resource or billing page]
  B2 -->|cancel preparation| B1
  B3 -->|step-up, confirm| E1
  E1 -->|Auth passkey| A[Auth: Exit sign-in ceremony]
  A -->|single-use proof| E2[Exit: status]
  E2 --> E3[Exit: data export]
  E2 --> E4[Exit: leave grace period]
  E2 --> E5[Exit: finalize withdrawal]
  E4 -->|Auth reauthentication| E6[Exit: grace period ended]
  E5 -->|Auth reauthentication| E7[Exit: withdrawal finalized]
  E2 -->|sign out| E1
```

### Base: start (`GET /identity/withdrawal/new`)

- Shows what withdrawal does, the 31-day grace period, and that preparation does not limit Base.
- Action: "Start preparing" (step-up required, as today).
- A Client already in preparation is redirected to the checklist.

### Base: checklist

- One row per condition (see [Checklist conditions](#checklist-conditions)): satisfied or blocked,
  count where relevant, reason when blocked, and a link to the page that resolves it, or a stated
  absence of one.
- Re-evaluated on every display. "Continue" is enabled only when all rows are satisfied.
- Action: "Cancel preparation" (step-up), returning to start.

### Base: enter grace period confirmation

- Re-evaluates the checklist; any blocked row returns the checklist with 422.
- States, in this order: Base sign-in and use stop immediately; the grace period can be ended from
  Exit; the exact cutoff, shown as a local date and time with time zone, computed as display time
  plus 2,678,400 s and labelled as approximate until confirmation; finalization becomes available
  after 7 days; withdrawal finalized at the cutoff cannot be undone; data export is available in
  Exit until finalization.
- Requires an explicit acknowledgement checkbox and the button "Start the grace period".
  The button must not say "withdraw" or "finalize".
- On success the Base RP session is removed and the browser goes to the Exit sign-in start. The
  committed cutoff is shown on the Exit status screen.

### Base: sign-in or request during pre

- Base sign-in, and any request with a session from before pre, shows a grace-period notice instead
  of signing in: the Base account is in its withdrawal grace period, status and cancellation are
  available in Exit, with a link to the Exit sign-in start. It issues no Base session.
- The notice is shown only after the Auth ceremony has identified the Client, so it reveals the
  state only to the account holder. Unauthenticated Base pages do not reveal it.

### Exit: sign-in start (`exit.umaxica.app`, linked from Docs)

- The only unauthenticated Exit entry. No homepage. Explains that sign-in uses the Auth passkey
  ceremony and that Base sessions do not apply.
- Every Exit failure before sign-in (not in pre, cutoff passed, mismatched or expired proof, unknown
  principal) shows the same generic failure response.

### Exit: status

- Shows: grace period start, cutoff, current database-clock state, finalize availability time (pre
  entry + 7 days), session expiry, and export state.
- Actions: data export, leave grace period, finalize withdrawal (shown as unavailable with its
  opening time before day 7), sign out.
- Identity changes (email, passkeys) are not offered; the screen says to leave the grace period
  and make them in Base.

### Exit: data export

- Follows the existing plan: at most one open export per pre record, encrypted JSON allowlist,
  private download through Exit, refused from the cutoff or after finalization.

### Exit: leave grace period

- Explains that leaving restores the Client only, not deleted Personas, Organizations or Avatars
  (ADR decision 8), and that Base sign-in reopens at the re-login time.
- Requires fresh action-specific Auth reauthentication before the commit.
- Result screen: grace period ended, the Base re-login time as a local date and time, and that a
  notice has been sent if a contact is available. The Exit session ends.

### Exit: finalize withdrawal (day 7 to before cutoff)

- Final confirmation states: irreversible; the Identity cannot be restored by anyone, including
  support; data export ends; physical deletion follows retention rules.
- Requires acknowledgement, the button "Finalize withdrawal", and fresh action-specific Auth
  reauthentication.
- Result screen: withdrawal finalized. The Exit session ends.

### Exit: sign out

- Revokes the Exit session server-side, deletes the Exit cookie, and redirects to the Exit sign-in
  start.

## Checklist conditions

| Condition | Blocks when | Resolution link | Source |
| --- | --- | --- | --- |
| Owned Avatars | Current ownership period (`valid_to = infinity`) in one of the Client's Organizations and state `active` or `archived` | Avatar delete (owner path to be built) | ADR decisions 4, 10 |
| Owned Organizations | Held through `EnterpriseOwnership`, state `active` or `inactive` | Organization delete (to be built) | ADR decisions 4, 10, 11 |
| Owned Personas | Held through `ClientPersonaOwnership`, state `active` or `inactive` | Persona delete (to be built) | ADR decisions 4, 5, 10 |
| Pending Avatar transfers | Any pending, unexpired transfer or reservation requested by the Client or its Personas | Transfer cancellation page, if any | Existing query |
| Missing lifecycle or ownership rows | Any legacy Persona or Enterprise without them | None; "contact support" text only | ADR decision 7 |
| Billing | While billing is unreleased: never (shown as "No billing in use"). After release: obligations decided with billing (see [Billing](#billing)) | Billing page | Billing source of truth, once it exists |
| Withdrawal blocking enforcement | Existing restrictions that refuse withdrawal | None | Existing policy |

Entry into pre requires the blocking count to be zero for each of owned Avatars, owned
Organizations (`Enterprise`), owned Personas and billing, and every other row to be satisfied.

Rules:

- "Zero" counts owner-resolvable states only, not rows. Suspended, banned, retained, discarded and
  deleted states never block and never count, so an operator action cannot make withdrawal
  unreachable.
- Clients can reach zero only through owner deletion of Avatars, Organizations and Personas, which
  does not exist yet. Public admission to pre stays closed until those deletion paths ship. The
  checklist suggests the order Avatar, then Organization, then Persona, because Organizations own
  Avatars and Persona deletion ends memberships; the binding order remains an ADR open question.

### Billing

Billing is not implemented: `Base::App::BillingsController#index` renders a placeholder and no
billing model, provider integration or ledger exists. The checklist distinguishes two cases:

- **Not applicable.** While billing is unreleased, no Client can hold a billing obligation, so the
  billing row is satisfied with the visible reason "No billing in use". This is a known absence,
  not a guess.
- **Cannot be determined.** Once billing exists, a failed or unavailable lookup counts as blocked
  and shows "cannot be checked now".

Release coupling: billing must not be released to app Clients until the withdrawal checklist
evaluates billing obligations against its source of truth. This condition belongs to the billing
release, so withdrawal does not wait for billing. Record it in the owned-resource ADR (or a billing
ADR) and in the billing release checklist.
- A condition that cannot be determined (query failure, missing rows, unavailable billing source)
  shows "cannot be checked now" and counts as blocked.
- The same domain logic renders the checklist and performs the authoritative recheck.

## State transitions

```mermaid
stateDiagram-v2
  [*] --> Active
  Active --> Preparation: start (step-up)
  Preparation --> Active: cancel preparation
  Preparation --> Pre: confirm, checklist passes under Client lock
  Pre --> ReloginPending: leave pre (reauth, now < cutoff)
  ReloginPending --> Active: DB clock >= re-login time
  Pre --> Final: finalize early (reauth, entry + 7 d <= now < cutoff)
  Pre --> Final: cutoff reached, Solid Queue job
  Final --> [*]: retention purge (separate rules)
```

- `ReloginPending` is a Client that has left pre but whose Base re-login time has not arrived. Base
  sign-in is refused with a screen that shows the re-login time; no Exit access remains.
- Leaving pre and early finalization both run under the Client lock and recheck: the pre record is
  the Client's current one and still in pre, the DB clock is strictly before the cutoff, the
  action-specific proof is valid and unconsumed, and retention or enforcement restrictions allow it.
- The cutoff is an authorization boundary, not a job outcome. From the cutoff, Exit sign-in, all
  authenticated Exit operations (including downloads and Range requests) and leaving pre are
  refused, whether or not the finalization job has run.
- The finalization job rechecks under the Client lock that the same pre record is current and that
  the DB clock is at or after the cutoff. It is idempotent and safely retried. A job that runs late
  never reopens Exit.

## Exit authentication

- Access performs the passkey ceremony on the credential's existing Access RP host. The RP ID does
  not change. Access owns ceremony rate limits.
- Access delivers a short-lived, single-use proof bound to: purpose (`exit_sign_in`,
  `exit_leave_pre`, `exit_finalize`), realm `app`, principal, the exact pre record, the browser
  request, and expiry. A normal sign-in or step-up proof conveys no Exit authority, and an Exit
  sign-in proof conveys no action authority.
- Cockpit consumes the proof once and issues the Exit session in the same transaction, under the
  Client lock. No new OIDC client, ID Token or Base session reuse.
- The Exit session is server-side, host-only cookie, expires at the earlier of issuance + 15 min and
  the cutoff, and is revoked on sign-out, leaving pre, finalization and cutoff.
- The wire shape, keys, TTLs and skew remain the open decisions in the implementation plan.

## Timing

All times come from the database clock. The application never uses Ruby time to decide a boundary.

| Boundary | Value | Inclusive rule |
| --- | --- | --- |
| Cutoff | pre entry + 2,678,400 s | Allowed while `now < cutoff` |
| Early finalization opens | pre entry + 604,800 s | Allowed while `opens <= now < cutoff` |
| Exit session expiry | min(issuance + 900 s, cutoff) | Allowed while `now < expiry` |
| Base re-login time | leave time + configured delay (about 1 h) | Allowed while `now >= re-login time` |

The re-login delay is a persisted snapshot taken when leaving pre, not a fixed 60-minute
requirement. The screen and the notification show the snapshot time.

## Notifications

| Event | Content |
| --- | --- |
| Entering pre | Pre entry time, cutoff, Exit sign-in link, where to report unexpected activity |
| Leaving pre | Time pre was left, Base re-login time, where to report unexpected activity |
| Final withdrawal (early or at cutoff) | Finalization time, that it is irreversible, that physical deletion follows retention rules |

- Each notice is sent once, after commit, to an available registered contact (email first).
  Contact data needed for the final-withdrawal notice is read before finalization commits.
- Notices contain no tokens, sign-in links carrying credentials, or personal data beyond what the
  channel already holds. The Exit link is the plain sign-in start.
- No contact or delivery failure never rolls back or delays the state change. Delivery outcome is
  observable without logging the address.

## Language and locale

- All screens and notices follow `docs/architecture/i18n.md` with explicit translation keys,
  including Japanese copy and the `ri` region parameter where Base already uses it.
- Times are shown in the Client's time zone with the zone named. Notices use the Client's language
  and time-zone preference at send time.
- The distinct labels "Start the grace period" and "Finalize withdrawal" must stay distinct in every
  locale.

## Acceptance criteria

Times below are relative to the pre entry time T on the database clock. "Just before" and "just
after" mean the nearest representable database time (1 µs) unless a test uses a coarser unit and
says so.

### Preparation and entry

1. While in preparation, Base sign-in, existing sessions and APIs work normally.
2. Each checklist row shows satisfied or blocked, with a reason and resolution link when blocked.
3. A blocking Avatar, Organization, Persona, pending transfer, missing lifecycle row or billing
   obligation each independently disables "Continue" and is refused at confirmation.
4. Non-blocking states (suspended, banned, retained, discarded, deleted) do not block.
5. A resource created in another tab after the confirmation screen is shown makes entry fail with
   the checklist (the creating writer takes the Client lock first).
6. A checklist condition that cannot be determined refuses entry and shows "cannot be checked now".
6a. While billing is unreleased, the billing row is satisfied and shows "No billing in use".
6b. After billing is released, a blocking billing obligation, or an unavailable billing source,
    refuses entry.
6c. Entry succeeds when owned Avatars, Organizations and Personas are each zero in blocking states,
    even if the Client still owns suspended or banned Avatars or retained Personas or Organizations.
7. On entry, new Base sign-in is refused, existing Base sessions and APIs are refused on their next
   request, and old authentication results cannot be replayed.
8. The confirmation screen uses "Start the grace period", shows the cutoff, and states that pre can be
   ended from Exit.

### Exit sign-in and sessions

9. Exit sign-in succeeds only through an Auth passkey proof for purpose `exit_sign_in`, bound to the
   current pre record and the initiating browser. Replayed, expired, cross-browser, cross-realm,
   cross-record, step-up and normal sign-in proofs are refused with the same generic response.
10. A Base session cookie gives no Exit access, and an Exit cookie gives no Base access.
11. Exit session at issuance + 900 s − 1 µs works; at + 900 s and after it is refused.
12. When the cutoff is earlier than issuance + 900 s, the session is refused at the cutoff.
13. Sign-out revokes the session server-side (the old cookie value is refused afterwards), deletes the
    cookie and redirects to the sign-in start.
14. Exit has no homepage; the root host does not reveal state.

### Boundary: 7 days (early finalization)

15. At T + 604,800 s − 1 µs, finalization is refused and the screen shows its opening time.
16. At T + 604,800 s, finalization with a valid `exit_finalize` proof succeeds.
17. At T + 604,800 s + 1 µs, the same succeeds.

### Boundary: 31 days (cutoff)

18. At T + 2,678,400 s − 1 µs, Exit sign-in, status, export download, leaving pre and finalization
    are allowed (subject to their other conditions).
19. At T + 2,678,400 s, all of them are refused.
20. At T + 2,678,400 s + 1 µs, all of them are refused.
21. A proof issued before the cutoff and presented at or after it is refused.

### Leaving pre and re-login

22. Leaving pre requires a fresh `exit_leave_pre` proof; the Exit sign-in proof or an
    `exit_finalize` proof is refused.
23. Leaving pre is allowed immediately after entering pre (no waiting period before it).
24. After leaving pre at L with re-login time R: Base sign-in at R − 1 µs is refused with a screen
    showing R; at R and R + 1 µs it succeeds.
25. Sessions that existed before entering pre never become valid again, before or after R.
26. Leaving pre restores no deleted Persona, Organization or Avatar.
27. The result screen shows R; the Exit session ends.

### Reauthentication failures

28. A failed, cancelled or expired Auth reauthentication leaves the state unchanged and returns to the
    action screen with a retry option.
29. A proof consumed once cannot be used again, including after a lost response; the user starts a
    new reauthentication.
30. An action proof bound to an earlier pre record (after leaving pre and re-entering) is refused.

### Races

31. Leaving pre and early finalization submitted concurrently: exactly one commits; the other is
    refused with the current state.
32. Leaving pre submitted at the moment the cutoff job runs: if the commit's DB time is before the
    cutoff and it takes the lock first, it wins and the job no-ops; otherwise the request is refused.
33. Two leave or two finalize submissions: one commits, the other sees the final state and creates no
    second notification or event.
34. A new resource created concurrently with entering pre cannot be created after entry commits.

### Solid Queue delay

35. With the finalization job delayed past the cutoff, leaving pre, Exit sign-in and downloads are
    still refused from the cutoff.
36. A delayed or retried job finalizes exactly once and no-ops if the pre record is no longer current.
37. A job that runs before the cutoff (clock skew, early schedule) does nothing and is rescheduled.

### Finalization

38. After early or cutoff finalization, the Identity cannot be restored, through Exit, Base or
    support, and the confirmation screen said so before the action.
39. Data export ends at finalization.
40. Physical deletion follows the existing retention rules and holds.

### Notification

41. Leaving pre sends one notice to an available registered contact with L, R and the report path.
42. No contact, or a delivery failure, still leaves the Client out of pre with the same R.
43. Entering pre sends one notice with the cutoff; final withdrawal sends one notice. Delivery
    failure changes neither state.
44. During pre, Base sign-in by the account holder shows the grace-period notice with the Exit link
    and issues no Base session; an unauthenticated visitor sees no withdrawal state.
45. With Japanese selected, every withdrawal screen and notice is in Japanese, times show the time
    zone, and the two action labels differ.

## Required amendments to accepted documents

These are proposals; none has been applied.

| Document | Current text | Proposed change |
| --- | --- | --- |
| `specs/client-withdrawal-exit/spec.md` AC-1 | Avatar eligibility and pending transfers | Owned Persona, Organization, Avatar per the owned-resource ADR, pending transfers, billing, fail-closed |
| AC-2 | "Confirmation" starts the window; 744 hours | Rename to entering pre; keep 2,678,400 s; add 7-day inclusive boundary |
| AC-2 / AC-3 | Recovery is a lifecycle step with its own deadline | Leaving pre needs no waiting period; add the Base re-login time after leaving pre |
| AC-4 | One proof for Exit login | Separate purposes for sign-in, leaving pre and finalization |
| `adr/app-com-withdrawal-deadline-snapshot.md` | "Recovery becomes available: 1 hour" after confirmed deactivation | Replace with a re-login delay measured from leaving pre; this changes an accepted ADR and its `TimingPolicyValue` order rule `recovery < early termination < retention` |
| `plans/2026-11-22-exit-withdrawal/implementation-plan.md` | "Withdrawal confirmation" terminology; `recovery_available_at` | Align terms; drop the pre-recovery wait |
| `Withdrawable::WITHDRAWAL_RECOVERY_DELAY` and `ClientWithdrawalConfirmation#recovery_available?` | 1 hour after `confirmed_at` | Follows the ADR change (implementation, later) |
| `ClientExitSession::LIFETIME_SECONDS` | 30 minutes | 15 minutes per the plan (implementation, later) |
| `adr/client-withdrawal-identity-closure-after-owned-resource-deletion.md` | No billing condition | Add billing as a fourth zero-count condition, the "not applicable while unreleased" rule, and the billing release coupling |

## Implementation options

- Screens stay server-rendered ERB with Rails forms, as the current Base withdrawal and Exit views
  are. Inertia Rails is an option for Base screens only if the owner chooses it; if chosen, the
  history-clearing behaviour at entry into pre must be specified, because pre stops Base.
- The `/withdrawal` route move follows
  [the route backlog](../backlog/2026-11-06-withdrawal-and-recovery-entry-gaps.md) and is not part
  of these requirements.

## Open decisions

1. **Billing blockers and source, decided with the billing design.** Interim handling and the
   release coupling are defined in [Billing](#billing). Still open: which obligations block
   (unpaid balance, active subscription, pending refund, open dispute, prepaid balance), which
   system is authoritative, and whether billing must be closed before pre or only before final
   withdrawal.
2. **Re-login delay.** Configured value, its persistence (snapshot at leave time), and the change to
   the deadline snapshot ADR.
3. **Proof purposes and wire contract** with Access, including the action reauthentication proof.
4. **Pre records after re-entry.** Whether a Client may enter pre again after leaving, and any limit.
5. **Owner deletion paths** for Persona, Organization and Avatar, including their refusal order (ADR
   open question).
6. **Assisted access** for users without a usable passkey (plan decision table).
7. **Notification channel and copy**, including the report path for unexpected activity.
8. **Exit root behaviour.** Redirect to sign-in start, or a non-disclosing 404.

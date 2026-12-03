# Base App Secret management with the existing Access Step-Up handoff

Status: RP-local approach approved by the user on 2026-12-01. The persisted shape below was approved
separately by the user on 2026-12-01. The current RP refusal remains until implementation is
verified.

The existing Access sign-in proof request reads Cockpit-owned Secret records. Revoking the record
locally affects subsequent verification without a new Access management API. Access continues to
perform Step-Up. Cockpit would own admission to the local mutation and the credential transaction.

The governing criteria are [the Secret ADR](../adr/base-secret-core-contract-precedence.md) and
[acceptance S9–S14](../specs/base-secret-core-contract/checklists/acceptance.md). Do not treat a
signed return URL or a generic fresh Step-Up as an operation grant.

## Proposed boundary

- Admit an explicit action for the signed-in Client on the owning RP session, after authorization
  and CSRF checks. Bind the operation and its owned credential or issuance to the pending Step-Up
  state. Keep navigation separate. Reuse the existing Access exchange and its issuer, client,
  subject, session, nonce, method and freshness checks.
- At write time, recheck the installed evidence's originating state and exact operation and target
  under the existing principal-first, RP binding and session lock order. Refuse on replacement,
  cancellation, expiry, logout or a changed target. Do not replay the submitted mutation
  automatically after Step-Up.
- Preserve the operation's existing single-use and replay rules. Before activation, specify the
  durable outcome used when the Zenith write commits but RP bookkeeping or the response fails. A
  retry must neither repeat an audited write nor treat an uncommitted write as successful.
- Commit rename and revocation with their source audit. Revocation must preserve required sign-in
  and Step-Up capabilities and use the existing lifecycle transition. Keep retention holds until the
  audited purge path is available.
- Manual issuance must bind reservation, one-time presentation and storage confirmation to the owner
  and RP session, preserve capacity and rate limits, and exclude plaintext from logs, Inertia,
  history and cache. Confirm the cleanup and retention path before enabling the add action.

## Acceptance

Reject fresh evidence from another scope, target, action, Client, RP session or browser and prove
CSRF, expiry, cancellation and revoke-versus-write behavior. Verify that a local revocation excludes
the record from the existing authentication proof operation. Cover the original name, capacity, rate
limit and missing-Step-Up cases, concurrent presentation, duplicate confirmation and response loss.
Do not remove the existing guards until the corresponding path is implemented and verified.

## Persisted shape for review

Before: no operation-specific RP Step-Up binding and no durable source mutation receipt.

After (only the new rows):

```text
RP App: rp_secret_step_up_intents
  rp_step_up_state_id bigint NOT NULL UNIQUE FK
  action              string NOT NULL, closed set
  target_ref          string NOT NULL

App Zenith: client_secret_management_receipts
  intent_ref          string NOT NULL UNIQUE
  client_id           bigint NOT NULL FK
  action              string NOT NULL, same closed set
  target_ref          string NOT NULL
  committed_at        timestamp NOT NULL
```

The closed action set is reserve, present, confirm, cancel, reattempt, rename and revoke. The
controller selects the action from the authorized operation, never from an unconstrained client
hint. The target is the existing server-created manual reservation operation locator for reserve,
the owned issuance reference for issuance actions, or the owned credential reference for rename and
revoke. The RP state owns the subject/session/browser result and expiry. Its immutable public
reference supplies the source receipt key. The writer derives the Client from verified authority and
the timestamp from the Zenith clock. Copies of action and target in the receipt preserve the
committed operation tuple independently of RP retention.

The source receipt is written with the credential transaction and prevents repeated mutation. A
retry must match the full tuple. Presentation records that disclosure was attempted, and a retry
never returns plaintext again. Use additive tables without backfill. Existing RP states remain valid
for their current non-Secret uses, but cannot authorize Secret management. Neither Access requests
nor public route contracts gain fields. Coordinate receipt retention with RP state expiry and source
audit retention before enabling purge.

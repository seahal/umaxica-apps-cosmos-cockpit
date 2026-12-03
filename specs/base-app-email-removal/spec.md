# Base App Email Removal

Status: implementing. The owner accepted the scope and decided D-1 (release the binding) on
2026-12-03. D-2 to D-4 keep current behavior, as recorded below, because the scope excludes changes
to the guard rules, the replacement path and the step-up scope catalog.

## Purpose

The signed-in Base App identity pages list the Client's email and open its edit page
(`/identity/emails/:id/edit`), but the email cannot be removed.
`Base::App::Identity::EmailsController#destroy` checks ownership and step-up and then always renders
"operation unavailable" (`app/controllers/base/app/identity/emails_controller.rb`, since
`f5584d1ef`). This change lets the owner remove the email when the account keeps the sign-in and
step-up methods it must keep.

[App NORMAL Sign-In and Removal Guard](../app-normal-sign-in-removal-guard/spec.md) already decides
which removals are allowed (its `AC-3`) and is implemented in `AuthMethodGuard.can_remove_email?`.
It excluded making removal endpoints available. This spec covers that remaining step for email.

## Current observations (2026-12-03, Cockpit `3ba548cd1` with uncommitted changes)

- A Client has at most one effective email: `ClientEmail` validates `user_id` uniqueness among rows
  with `binding_finalized_at` set and `binding_released_at` empty. Retired rows stay in the table.
- Replacing the email after step-up (`FirstEmailCredentialWriter`, `purpose: "addition"`) releases
  the previous row with `release_binding!` and records a `released` event in
  `ClientContactAuditOutbox` in the same transaction. Removal can reuse that event name.
- `ClientEmail` has an `undeletable` flag, and `before_destroy` refuses to destroy such a row.
- `AuthMethodGuard.can_remove_email?` compares `AuthenticationCredentialInventory` before and after
  excluding the email. In NORMAL it refuses a removal that leaves no usable sign-in method.
- `BaseAppPasskeyRemoval` is the existing removal writer pattern: lock the RP session binding and RP
  session, then the Client, recheck step-up evidence, apply the guard, write the audit record and
  the change in one owner transaction, and resolve a lost acknowledgement from the audit record.
- The email edit page renders only the notification preferences form and has no removal control.

## Scope

In scope, App realm only:

- A removal control on the email edit page, with a confirmation step.
- `DELETE /identity/emails/:id` removing the Client's own email.
- The removal writer, its guard check, its audit record and its idempotency.

Excluded: Org; telephone, TOTP and passkey removal; email replacement; changes to the
`AuthMethodGuard` removal rules; Access-side sign-in changes; Security Mode changes; session
revocation; Activity Log presentation; operator-side email management.

## Acceptance

- AC-1. The edit page of an owned email offers removal. Another Client's email is not found. A row
  marked `undeletable` or already released shows no removal control, and a removal request for it is
  refused without changing anything.
- AC-2. Removal requires the current authenticated App RP session and step-up evidence for scope
  `settings_email`, both rechecked against the live RP session when the removal commits. Evidence
  whose methods (`amr`) the Client's current Security Mode does not allow is refused, as for passkey
  removal.
- AC-3. Removal is refused unless `AuthMethodGuard.can_remove_email?` allows it at commit time under
  the Client lock. A refused removal leaves the email effective and shows a message that names the
  missing requirement in user terms, without account details.
- AC-4. Concurrent removals, and a removal concurrent with an email replacement or another
  credential removal for the same Client, are serialized under the Client lock. No interleaving
  leaves the account below the `AC-3` requirement or leaves two effective emails.
- AC-5. The removal and its `ClientContactAuditOutbox` `released` event (contact kind `email`)
  commit in one transaction, together with the Client's MFA status refresh. A lost acknowledgement
  is resolved from that audit record without a second event. A repeated request after success finds
  no effective email and changes nothing.
- AC-6. After removal, the address no longer selects the Client for sign-in or receives step-up or
  notification email, the email list shows no effective email, and the list offers addition again
  under its existing rules. Existing sessions and unexpired step-up evidence stay valid.
- AC-7. A successful removal returns to the regional email list with status 303. The JSON and HTML
  failure paths use the existing Base App error responses and never echo the address.

## Decisions

- D-1 (decided by the owner, 2026-12-03). Removal releases the binding (`release_binding!`) and
  keeps the row as retired history, as replacement does. The row is not destroyed.
- D-2 (current behavior kept). ADVANCED accounts may remove their email when `AuthMethodGuard`
  allows it; no ADVANCED-specific rule is added. Changing this needs a new decision.
- D-3 (current behavior kept). A released address follows the same re-registration rules as an
  address released by replacement. This change adds no rule of its own.
- D-4 (current behavior kept). Removal uses the existing `settings_email` step-up scope already
  declared for `destroy`.

## Verification approach

- Writer tests through the public operation: allowed removal, guard refusal in NORMAL and ADVANCED,
  `undeletable` and already-released rows, another Client's email, revoked or replaced RP session,
  missing or disallowed step-up evidence at commit, replay after success, and lost-acknowledgement
  recovery from the audit record.
- Concurrency tests: two removals, and removal against replacement, commit at most one change.
- Controller tests for `DELETE /identity/emails/:id`: 303 to the list on success, refusal paths,
  step-up redirect, cross-account 404, and absence of the address in responses.
- Update `docs/security/step-up-operation-inventory.md` and the applicable `docs/checklists/`
  entries.
- Record evidence under `evidence/` with the revision, commands and observations.

Evidence: [2026-12-03 verification](../../evidence/2026-12-03-base-app-email-removal-E5R7.md).
`AC-4` concurrency, `AC-5` lost-acknowledgement recovery, the `AC-6` Access-side effects and the
browser flow remain unverified, so the status stays `implementing`.

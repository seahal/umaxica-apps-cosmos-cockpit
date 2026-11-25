# Client Withdrawal Closes the Identity After Owned Resources Are Deleted

## Status

**Accepted (2026-11-23). Not implemented.** This decision defines what app Client withdrawal
removes and what it requires first. It does not change the withdrawal deadlines, the exit portal,
or the Access proof contract.

## Context

App sign-up does not leave a bare `Client`. The first visit to the app selector runs
`BaseSelectorBootstrapAuthority`, which provisions a `ClientPersona` ("Default Persona"), a
`ClientIdentity`, a `PersonaAssignment`, an owner-held `Enterprise` ("Personal Organization"), its
root `EnterpriseUnit`, an owner `PersonaMembership`, and an `Avatar` ("Default Avatar") with its
`Handle`, moniker, Enterprise ownership period and Persona binding.

These rows behave as hidden infrastructure. A Client can list them, can create and rename Avatars
through the Base Self-RP API, and can do nothing else: Personas and Organizations cannot be
renamed, and none of the three can be deleted. Meanwhile the withdrawal checklist
(`ClientWithdrawalChecklistQuery`) blocks confirmation while any active Avatar is available, and
the 2026-11-22 handoff told blocked users to contact support. Because every app Client receives a
default Avatar, no Client can complete self-service withdrawal.

The earlier proposal to let withdrawal suspend Avatars, and recovery restore them
(`plans/backlog/2026-10-19-withdrawal-avatar-preparation-and-restoration.md`), would make
withdrawal a writer of Avatar, Persona and Organization lifecycle state across three databases.

## Decision

1. **Provisioned resources are ordinary resources.** The Persona, Organization and Avatar created
   at sign-up are a convenience, not a separate class. After creation, they have the same
   visibility, rename and deletion rights as resources the Client creates later. No code may
   identify them by their initial names, because owners can rename them.
2. **Owners can rename and delete them.** Persona, Organization (Enterprise) and Avatar each
   support owner rename and owner deletion. Deletion is logical: a lifecycle transition, with
   physical removal left to retention purge. The last remaining resource of each kind can be
   deleted.
3. **Withdrawal closes the Identity.** Withdrawal is the logical deletion of the `Client`
   (the Identity), with its `ClientIdentity` following the Client. It uses the existing withdrawal
   lifecycle and retention columns and deadlines (`app-com-withdrawal-deadline-snapshot.md`).
   Withdrawal does not suspend, delete or otherwise transition any Persona, Organization or Avatar.
4. **Withdrawal requires zero owner-resolvable owned resources.** Confirmation is refused while the
   Client owns any of the following in a blocking state (decision 10):
   - a Persona held through `ClientPersonaOwnership`;
   - an Organization (Enterprise) held through `EnterpriseOwnership`;
   - an Avatar whose current ownership period (`valid_to` is `infinity`) belongs to one of the
     Client's Organizations.

   Memberships in Organizations owned by others, and Avatar bindings to Avatars owned by others, are
   not counted.

5. **Deleting a Persona ends its participation.** Persona deletion ends that Persona's memberships
   and Avatar bindings, including those in Organizations owned by others. This is what makes
   decision 4 sufficient without counting memberships.
6. **The check is authoritative at confirmation.** Confirmation locks the `Client` row and recounts
   under that lock. Persona, Organization and Avatar creation take the same Client lock first, so a
   resource created from another tab cannot slip past the check. Pending Avatar transfers still
   block confirmation as before.
7. **Missing ownership or lifecycle data fails closed.** A Persona or Enterprise created through the
   legacy bootstrap path without its lifecycle and ownership rows cannot prove a non-blocking state.
   It blocks withdrawal until those rows are backfilled; it is never counted as zero.
8. **Recovery restores only the Client.** Resources the owner deleted stay deleted. Recovery does
   not recreate or restore Personas, Organizations or Avatars.
9. **A Client with zero resources is a valid steady state.** The selector must not silently
   reprovision deleted resources. Default provisioning runs once, right after registration. A Client
   with no active Persona, Organization or Avatar can still reach resource creation, identity
   settings and withdrawal.
10. **Only owner-resolvable states block.** A state blocks withdrawal when the owner can still use,
    restore or delete the resource. A state that only an operator can change never blocks, so an
    operator action cannot make withdrawal permanently unreachable. Withdrawal leaves such resources
    in their current state.

    | Resource            | Blocking states      | Non-blocking states                |
    | ------------------- | -------------------- | ---------------------------------- |
    | Avatar              | `active`, `archived` | `suspended`, `banned`, `deleted`   |
    | Persona, Enterprise | `active`, `inactive` | `retained`, `discarded`, `deleted` |

    `archived` blocks because the owner can restore it at any time; otherwise archiving would
    bypass deletion. The Avatar rule follows the owner transitions in `AvatarLifecycle::Transition`
    (`active <-> archived`, `active -> deleted`, `archived -> deleted`); `suspended` and `banned` are
    changed only by admin, moderator or system actors.

    No current writer or document defines the Persona and Enterprise lifecycle states. This record
    defines them: `active` is in use; `inactive` is hidden by its owner and owner-restorable;
    `retained` is held by an operator, for example for a legal hold, and is not owner-changeable;
    `discarded` and `deleted` are logically deleted. The lifecycle writers introduced for owner
    rename and deletion must enforce these meanings.

11. **Operator-held Avatars do not block Organization deletion.** An Enterprise can be logically
    deleted while it still owns Avatars in `suspended` or `banned`. Those Avatars keep their current
    ownership period and state; their moderation history stays in `avatar_lifecycle_events`.
    Avatars in `active` or `archived` still block deletion of the Enterprise that owns them.

## Consequences

- Withdrawal becomes a single-principal operation that does not write another database's lifecycle
  state, and the Avatar suspension and restoration backlog item no longer applies to withdrawal.
- The checklist message changes from "contact support" to the list of owned resources the Client
  must delete. The checklist query gains Persona and Organization counts.
- New owner operations are required: Persona and Organization rename, and Persona, Organization and
  Avatar deletion, each through a lifecycle writer with Chronicle records.
- Avatar owner deletion needs an owner-authorized `active -> deleted` path; the current transition
  service has no in-app caller.
- Organization deletion needs explicit refusal rules, such as other active members, Avatars it still
  owns in a blocking state (decision 11) and pending transfers. A Client who cannot delete a shared Organization needs a way to
  transfer its ownership; none is exposed today.
- `BaseSelectorBootstrapAuthority` must stop running on every selector visit. Today it may return a
  deleted Persona or create a new Organization after the owner membership ends.
- The app selector and Avatar-required gates need an explicit no-context state that still allows
  creation, settings and withdrawal.
- Legacy Persona and Enterprise rows without lifecycle and ownership rows need a backfill before
  withdrawal can open for those Clients.

## Open Questions

- The order and refusal rules for deletion: Avatar, then Organization, then Persona, or a
  different order.
- Whether deleted resources keep their handles and names reserved during retention.

## Relationship to Existing Decisions

- Amends `acme-account-organization-bootstrap-boundary.md`. Decision 6, which treated Identity-only
  states as abnormal, no longer applies after an owner deletes resources. Bootstrap still creates
  the initial graph atomically.
- Supersedes the 2026-11-22 handoff's rule that an active Avatar blocks withdrawal with a
  "contact support" action. It narrows the Avatar eligibility in `specs/client-withdrawal-exit`
  AC-1 to decision 4.
- Uses the Avatar lifecycle states of `avatar-lifecycle-state-authority.md` and the retention
  columns of `retention-lifecycle-column-boundary.md` without changing them.
- Applies to app Client only. Org Operator departure remains under
  `sign-withdrawal-and-membership-surface-policy.md`, and com is out of scope.

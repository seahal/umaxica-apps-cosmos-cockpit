# App withdrawal checklist and recovery experience

Status: Backlog. This proposal covers Client withdrawal in App. Operator departure in Org and
Com are outside scope. The [accepted withdrawal spec](../../specs/client-withdrawal-exit/spec.md)
and [Exit implementation plan](../2026-11-22-exit-withdrawal/implementation-plan.md) provide
the lifecycle context. The [Base route proposal](2026-11-06-withdrawal-and-recovery-entry-gaps.md)
tracks the proposed move to `/withdrawal`.

## Base preparation and entry into pre-withdrawal

Use [Fly.io's self-service guidance](https://www.fly.io/blog/self-service-account-deactivation/)
as a reference for presenting blockers and linking to the actions that resolve them. Display
each condition as satisfied or blocked, explain each blocker, and link to the corresponding
resolution when available. Base remains available while the user resolves checklist items. Once
Rails verifies every condition, ask the user to confirm entry into pre-withdrawal. Entering that
state stops normal Base login and session access and opens the Exit window.

The [owned-resource ADR](../../adr/client-withdrawal-identity-closure-after-owned-resource-deletion.md)
defines blocking states for owned Personas, Organizations, and Avatars. An active owned Avatar
blocks withdrawal, and Avatar freeze alone does not establish eligibility. Pending Avatar
transfers also block confirmation. Mark preparation complete only when the blocking counts
for owned Avatars, Organizations, Personas, and billing are all zero and the other required
checks pass. Use the ADR to distinguish blocking resource states from retained records.

The current checklist query checks available Avatars and pending transfers. Reconcile the full
checklist with the ADR before implementation. Define which billing obligations block withdrawal
and which source can verify that none remain before implementing the billing check.

Reuse the domain eligibility rules for rendering the checklist and for the authoritative
recheck under the Client lock when entering pre-withdrawal. Coordinate with resource and transfer writers so
concurrent changes cannot invalidate the check before commit. Deny confirmation if eligibility
cannot be verified. Users resolve prerequisite resource states before confirmation. The
withdrawal workflow handles session and credential revocation automatically.

## Exit and recovery

Umaxica Docs should link directly to Base preparation and Exit sign-in. Keep pre-withdrawal
operations on the Exit App subdomain and omit a homepage. Exit admits only Clients in an
eligible pre-withdrawal state within the 31-day window. Use Auth verification and a separate
Exit session with the planned 15-minute maximum. Leaving pre-withdrawal and finalizing early
each require fresh, action-specific Auth verification. Identity changes take place in Base
after login becomes available again.

Allow the Client to leave pre-withdrawal before the deadline, subject to recovery eligibility.
After successful recovery, defer Base login for approximately one hour from the time the Client
leaves pre-withdrawal. The exact delay may vary. Tell the user when Base login will be available
again. Notify the user through an available registered contact channel, such as email, after
recovery succeeds. Include the recovery time and where to report unexpected activity. Recovery
remains effective when no contact channel is available or delivery fails.

## Withdrawal deadline and finalization

Set the deadline at 2,678,400 seconds (31 × 24 hours) after entering pre-withdrawal, using the
recorded database-clock entry time. Show the exact cutoff when the Client enters pre-withdrawal
and in Exit. From day 7 until the cutoff, an eligible Client can choose early finalization.
Once withdrawal is finalized, the Identity cannot be restored, including through support or
administrative intervention.

Under the Client lock, check that the Client remains in pre-withdrawal and the current time is
strictly before the deadline when committing recovery or early finalization. At the deadline,
reject recovery and end Exit access, including downloads, regardless of background job timing.

Use Solid Queue for deadline-driven finalization. The worker rechecks that the same
pre-withdrawal record is current and its deadline has arrived before acting, and can retry safely.
Apply retention rules separately to physical deletion.

This proposal revises the terminology and timing in the accepted spec and existing plan,
which call the start of the reversible window withdrawal confirmation. Reconcile those
documents before implementation.

## Next design step

Reconcile the spec, ADR, implementation, and tests before finalizing the checklist. Confirm the
presentation and resolution link for each blocker, the shared domain logic, and the notification
delivery contract before selecting classes, APIs, or database changes.

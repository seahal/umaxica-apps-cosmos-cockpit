# Client withdrawal and exit

Status: accepted

Implementation is paused.

The owner-approved handoff defines Client withdrawal preparation, confirmation, and the separate
exit surface. See the [implementation plan](../../plans/2026-11-22-exit-withdrawal/implementation-plan.md)
for the supplied requirements, A–X acceptance cases, integration decisions, and release conditions.
The criteria below summarize the owner-approved scope.

- AC-1: A Client can prepare or cancel withdrawal while retaining normal access during preparation.
  Confirmation rechecks Avatar eligibility and pending transfers under the Client lock.
- AC-2: Confirmation writes one immutable deadline snapshot anchored to the database clock. The
  exit window closes exactly 744 hours after confirmation. Recovery and early termination recheck
  deadlines and retention guards under the Client lock.
- AC-3: Confirmation freezes normal access, invalidates old authentication results by epoch, and
  triggers retryable revocation of existing RP sessions.
- AC-4: Exit credentials are isolated from normal sessions and bound to one withdrawal confirmation.
  Access must supply purpose-bound, single-use proof before exit login can be enabled.
- AC-5: The authorized exit surface serves the approved encrypted JSON export directly, with
  at most one open export per confirmation and no access past the exit deadline.

Operator withdrawal remains on the existing approved lifecycle pending a separate data-shape
decision. Access and Visa changes are outside this repository. Verification must cover boundary
times, stale sessions and proofs, cross-surface access, and withdrawal/transfer races at the public
entry points.

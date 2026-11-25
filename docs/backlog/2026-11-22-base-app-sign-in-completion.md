# Complete Base App sign-in after Experience review and Avatar selection

Status: Proposal for review. No implementation, schema change, or protocol change is approved by
this entry.

## Current boundary

[Visa's authorization-result handler](../../../umaxica-apps-cosmos-access/app/controllers/concerns/base_fapi_authorization_result.rb)
sets Visa session cookies before redirecting to the registered Base OIDC callback. The
[Base callback](../../app/controllers/concerns/base_fapi_callback.rb) installs an authenticated RP
session and redirects to the saved return path. The [Base Selector](../../app/controllers/base/app/selectors_controller.rb)
then uses that session to establish the chosen context when needed.

## Proposed sequence

1. Visa authenticates the user and, if necessary, resolves the session limit before returning to
   Base. Retain a durable record of the attempt and of any prior sessions ended during resolution.
   Keep the new attempt pending and reserve its slot until completion, cancellation, or expiry.
   A pending attempt must not grant ordinary session access. Define the required changes to Visa
   issuance and handoff before implementation.
2. Base validates the OIDC callback and establishes short-lived state bound to the originating
   browser, authorization result, subject, and sign-in attempt. At this point Base issues no
   ordinary authenticated RP session.
3. Base offers Experience review when both stores contain an explicit value for an item and those
   values differ. The user can keep the account value, choose to adopt the browser value for
   individual items, or skip. Browser values are display preferences only. Stage the selected
   changes in the attempt and preserve both stores until completion. Ignore request-local
   overrides and derived defaults in the comparison.
4. The initial Selector determines the Avatar and eligible Persona, organization, and unit.
   Revalidate the selected context and any Experience changes at completion. Complete sign-in by
   establishing the selected Base RP session and applying only the Experience changes the user
   confirmed to Account Experience. Continue to the validated return path. The post-login
   Switcher retains responsibility for later context changes.

See the [Avatar-first selection proposal](2026-11-22-base-app-avatar-first-selection.md) and the
[Experience redesign backlog](../../plans/backlog/2026-11-07-experience-consent-affinity-redesign.md).

## Deadline and incomplete attempts

Use the original 30-minute sign-in deadline across the Base callback, review, Selector, and final
commit. Use the earliest applicable deadline when Access and Base have separate bounds. Preserve
any shorter limit of an upstream step while that step is active. Entering Base or opening another
screen does not restart the clock.

Check the immutable deadline against trusted server time on every advance and at the final
commit. An attempt is expired at the deadline itself. Each owner validates the deadline for
its part of the flow.
Cancellation or expiry leaves a retained, unusable attempt record, with any ended sessions
remaining ended. It applies no staged Experience changes and issues no Base session. Solid Queue
reconciles overdue attempts idempotently. Base expires its pending state, and Visa releases its
reserved capacity under its own transition rules. The expired reservation stops counting
toward capacity at the deadline even if the job runs later. A delayed job must not extend the
deadline or expire a successfully completed attempt.

## Review questions

- What narrowly scoped proof lets Base proceed before either side grants an ordinary session?
  Define replay, browser binding, and protection for reads and writes in both pending screens.
- Where is the completion decision made when Visa, the Base RP session, and Account Experience
  use separate persistence boundaries? Specify how retries, partial failures, and uncertain
  outcomes preserve session capacity and avoid applying Experience changes for abandoned attempts.
- How does finalization race with expiry, cancellation, or changed Avatar permissions? Define the
  single winning transition, independent reconciliation, and the evidence retained by each owner.
- What does the browser see if a different device changes an Experience value after review, or
  if the user has no eligible Avatar before the deadline? Verify recovery and skipping without
  changing the original deadline.

## Independent review findings

- The existing Visa result issues a session and credentials, and the existing Base finalizer
  consumes evidence tied to that Visa session. Define a handoff usable only for the pending
  attempt. Before activation, the pending record must not authorize SSO, ordinary token use, or
  protected Base routes. Define how credential expiry and revocation are checked at activation.
- Choose one durable completion decision across Visa and Base. Distinguish a committed sign-in
  with a lost response from an abandoned attempt. Define the order and recovery of Visa
  activation, Base session issuance, and Account Experience persistence. If Experience can be
  saved after authentication commits, that separate outcome needs an explicit decision.
- Count pending reservations and active sessions together under the same per-subject Visa
  admission lock. Cover competing admissions, supersession, and races among completion,
  cancellation, and expiry.
- Retain transition and prior-revocation references for audit. Keep staged preferences in
  bounded attempt state and discard them on terminal failure. Keep credentials and preference
  values out of audit records. Verify failure and retry behavior at each persistence boundary.

These findings remain open design work.

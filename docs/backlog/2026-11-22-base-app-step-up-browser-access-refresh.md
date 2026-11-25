# Base App step-up after Visa browser access expiry

Status: open decision. Governance and Access own the relevant boundaries. This item records the
observed behavior and the unresolved choice about refresh during step-up.

## Observation

On 2026-11-22 JST, Visa established the browser login at approximately 14:40:51. Base App step-up
succeeded with an authentication time of 14:43:41. The RP-local evidence expired at 14:48:41.
New step-up requests at 14:49:04 and 14:49:17 reached Visa, which returned `login_required`
before handing off to Auth. The Governance session was still valid at that point.

Access SQL logs from the successful attempt show reads of the device session, root and grant
before ceremony creation. The two refusals show the PAR read and deletion without those reads.
This matches the `BasePushedAuthorizationConsumer` branch where Visa could not resolve an
existing browser session. Visa issues the browser access credential for five minutes at sign-in.
Expiry is consistent with the timing. The logs do not distinguish an absent credential from an
expired or otherwise invalid credential. The inspected step-up path showed no revocation or
replacement of the existing root or its refresh credential.

The RP-local step-up evidence lifetime and the Visa browser access credential lifetime are
independent five-minute windows. Successful step-up does not extend the latter in the inspected
flow. For a correlated `login_required`, Governance records a refusal and shows a fresh
sign-in prompt without installing step-up evidence.

## Decision to revisit

Decide whether a step-up request should leave refresh outside the ceremony, or whether Visa
should obtain fresh browser access through its existing refresh authority before admitting
step-up. If refresh remains outside the ceremony, decide which entry point provides the supported
recovery path. If refresh is included, define who performs it, what a refusal does, and how the
request remains bound to the same live root, subject and RP grant.

Before choosing either behavior, distinguish a missing browser access credential from an expired
one using bounded diagnostics. Verify the behavior with a live Governance session and expired
Visa browser access, including cancellation, replay and a concurrent sign-out. Check the root,
grant, browser cookies and refresh credentials for unintended replacement or revocation on both
success and refusal.

Related: [Base RP boundaries with Visa and Auth](2026-11-21-base-external-auth-boundaries.md),
[Base FAPI step-up specification](../../specs/base-fapi-step-up/spec.md).

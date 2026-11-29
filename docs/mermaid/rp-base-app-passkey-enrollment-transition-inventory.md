# Base App RP passkey enrollment transitions

Governance owns the enrollment state in the Base App RP database. The enrollment refers to its
originating RP session and Client public reference. Access owns the WebAuthn ceremony.

`RpPasskeyEnrollmentIssuer` creates an Issued enrollment only under the Client lock, authorized by
current Step-Up evidence or, for a first authenticator, by bootstrap. Bootstrap repeats
`StepUpBootstrapEligibilityQuery` under that lock, so credential history (including revoked or
unusable credentials) refuses it. The enrollment records the bootstrap decision. Completion rechecks
first-method eligibility under the Client lock before inserting a bootstrap passkey. A bootstrap
registration grants no Step-Up freshness.

| From                 | To                             | Intended trigger                                                  |
| -------------------- | ------------------------------ | ----------------------------------------------------------------- |
| Issued               | Admitted                       | Access accepts the handoff and binds its ceremony.                |
| Admitted             | Candidate received             | Governance accepts the signed candidate from Access.              |
| Candidate received   | Completed                      | Governance confirms the principal commit or recovers its receipt. |
| Any unfinished state | Cancelled, expired, or refused | The attempt ends without a principal commit.                      |

`RpPasskeyEnrollment#transition!` locks the attempt and records the change and reason in the same RP
transaction. Capacity queries exclude attempts at or beyond their deadline even before an expiry
transition is recorded. Admission and candidate rows have separate required fields.

The browser and peer handlers for these transitions are tracked in the
[passkey management plan](../../specs/base-app-passkey-addition/plan.md).

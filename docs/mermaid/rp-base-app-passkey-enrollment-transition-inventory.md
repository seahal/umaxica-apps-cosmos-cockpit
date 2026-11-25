# Base App RP passkey enrollment transitions

Governance owns the enrollment state in the Base App RP database. The enrollment refers to its
originating RP session and Client public reference. Access owns the WebAuthn ceremony.

| From | To | Intended trigger |
| --- | --- | --- |
| Issued | Admitted | Access accepts the handoff and binds its ceremony. |
| Admitted | Candidate received | Governance accepts the signed candidate from Access. |
| Candidate received | Completed | Governance confirms the principal commit or recovers its receipt. |
| Any unfinished state | Cancelled, expired, or refused | The attempt ends without a principal commit. |

`RpPasskeyEnrollment#transition!` locks the attempt and records the change and reason in the same
RP transaction. Capacity queries exclude attempts at or beyond their deadline even before an
expiry transition is recorded. Admission and candidate rows have separate required fields.

The browser and peer handlers for these transitions are tracked in the
[passkey management plan](../../specs/base-app-passkey-addition/plan.md).

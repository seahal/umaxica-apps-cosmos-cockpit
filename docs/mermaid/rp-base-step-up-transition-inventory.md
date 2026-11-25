# Base RP Step-Up Transition Inventory

Both Base cells own their pending state, evidence and audit outbox.
`RpStepUpStartIssuer` creates the pending request before sending PAR. The client assertion includes the expected subject and grant.
`RpStepUpStateTransitionWriter` owns subsequent transitions and serializes them
with RP session revocation.

| From | To | Condition |
| --- | --- | --- |
| Pending | Dispatching | The code callback matches the issuer, initiating browser and live RP session. |
| Pending | Cancelled | A correlated `access_denied` callback closes the state and returns to the stored page. |
| Pending | Refused | Visa rejects PAR or returns another correlated OIDC error. For `login_required`, the callback displays a fresh sign-in prompt after recording the refusal. |
| Pending | Expired | The 15-minute pending period elapses. |
| Dispatching | Installed | The ID Token verifies and the RP session remains eligible. Evidence and audit commit with the transition. |
| Dispatching | Refused | Visa explicitly refuses code redemption, or the returned claims or the live session fail installation checks. |
| Dispatching | Indeterminate | The token exchange outcome is uncertain or the 60-second dispatch deadline elapses. |

A correlated browser mismatch, malformed result or duplicate callback records a rejection without changing the request state. For an unknown state, the rejection is recorded once per authenticated RP session using a digest as the reference.

Evidence is session-bound and reusable only while `auth_time <= now < auth_time + 300`.
The [step-up specification](../../specs/base-fapi-step-up/spec.md) defines the full contract.

# Base App social link attempt transitions

Governance owns the attempt, its browser and RP session binding, its tab version, and the
transition history in the Base App RP database. Access owns provider verification. The
[approved link contract](../../specs/base-app-social-identity-management/contracts/settings-link-draft.md)
defines the exchanged fields.

Governance implements the attempt issuer, signed admission and candidate exchanges, and the
receipt-backed finalizer and the fixed Base App return route. The browser start handoff uses a
signed Access challenge followed by a signed, encrypted Base App response. Access checks its own
browser binding before consuming admission, then runs the provider strategy. The provider
callback claims one OAuth state before token exchange. Local verification covers both providers'
launch and cancellation and the Base App completion form. Live provider sign-in and the full
cross-repository browser journey remain unverified.

| From | To | Authority |
| --- | --- | --- |
| None | `issued` | Base App creates an attempt after authenticated, authorized, CSRF-protected initiation and Step-Up. |
| `issued` | `admitted` | Governance accepts the matching signed Access admission. |
| `admitted` | `candidate_received` | Governance accepts the matching Access-signed provider facts and creates one immutable candidate. |
| `candidate_received` | `completed` | Governance confirms the principal binding and matching durable audit receipt. |
| Any unfinished state | `cancelled`, `expired`, or `refused` | Governance records the outcome of the bound operation. |

`RpSocialLinkAttempt#transition!` checks the applied edge and expected version under a row lock.
The transition row is written in the same database transaction. Terminal states have no outgoing
edges. The candidate is never itself an authentication credential.

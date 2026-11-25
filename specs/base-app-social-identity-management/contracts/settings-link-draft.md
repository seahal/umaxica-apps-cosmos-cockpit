# Base App settings social link data shape

Status: accepted by the owner, 2026-11-23. D-4 through D-7 are recorded in the
[settings spec](../spec.md).

## Before

There is no settings social-link attempt, candidate, or signed settings social-link operation.
The existing social binding has an immutable provider and issuer/subject. The existing outbox stores
one operation reference and one identity reference for each audit event.

## After

App RP database, required columns and proposed uniqueness:

| Record | Columns | Constraints |
| --- | --- | --- |
| `rp_social_link_attempts` | `id: bigint`, `public_id: string`, `rp_session_id: bigint`, `provider: string`, `state: string`, `version: integer`, `browser_binding_digest: binary`, `attempt_ref_digest: binary`, `expires_at: timestamptz`, `created_at: timestamptz`, `updated_at: timestamptz` | Unique public ID and attempt digest. Session foreign key. Provider enum `google, apple`. State enum `issued, admitted, candidate_received, completed, cancelled, expired, refused`. Version starts at zero. |
| `rp_social_link_transitions` | `id: bigint`, `attempt_id: bigint`, `version: integer`, `from_state: string`, `to_state: string`, `reason: string`, `occurred_at: timestamptz` | Append-only history after issuance. Foreign key to the attempt and unique `(attempt_id, version)`. |
| `rp_social_link_candidates` | `id: bigint`, `attempt_id: bigint`, `issuer: string`, `subject: encrypted text`, `audience: string`, `candidate_digest: binary`, `result_ref_digest: binary`, `created_at: timestamptz` | One immutable candidate per attempt, enforced by a unique foreign key. |

The RP session and its immutable identity binding identify the Client. The initiation route
supplies the provider. Governance generates the tab handle, attempt secret and browser-binding
digest, owns the state and version, and sets the ten-minute expiry from the RP database clock.
The signed Access result supplies issuer, subject and audience. The Governance transition writer
records each applied edge and reason from the RP database clock. Candidate and result digests are
derived. The optional candidate is represented by absence of a child row. Provider and lifecycle
state are independent enums. No tuple is added. The new tables are additive.

In the App principal database, settings link writes the existing outbox shape with the attempt's
public ID as `operation_ref` and the created binding's ID as `identity_ref`. Add an operation
uniqueness constraint for `linked` receipts. Confirm retained operations are unique before
installing it. Registration and unlink keep their existing reference and payload shapes.

## Signed Access exchanges

Extend the existing signed request envelope with these operation-specific claims and result
fields. The snippets omit standard issuer, audience, request ID, expiry and signature fields.

```json
{
  "settings_social_link_admission": {
    "request": {"attempt_ref": "opaque"},
    "success": {"status": "admitted", "sub": "client-public-id", "provider": "google", "expires_at": "RFC3339", "flow": {"id": "attempt-public-id", "version": 1}}
  },
  "settings_social_link_candidate": {
    "request": {"attempt_ref": "opaque", "sub": "client-public-id", "provider": "google", "provider_issuer": "issuer", "provider_subject": "subject", "provider_audience": "audience", "outcome": "verified"},
    "success": {"status": "candidate_received", "flow": {"id": "attempt-public-id", "version": 2}, "result_ref": "opaque"}
  }
}
```

Governance accepts provider facts only from the authorized Access signer for the matching attempt.
A retry of an identical verified candidate returns the same result for the same stored candidate,
subject to the expiry rules. The candidate operation also accepts `outcome: "cancelled"` or
`outcome: "refused"` with the attempt reference, Client subject and provider. Those variants carry
no provider credential fields, transition to the corresponding terminal state and return only the
status and flow handle. Refused exchanges use an explicit status and avoid account-existence details.
Existing authentication and registration operations keep their current shapes.

## Browser return

The fixed Base App completion path may carry the non-authorizing `flow_id` and `flow_version`.
They identify the per-tab flow and carry no provider data or secrets, as the
[per-tab flow ADR](../../../adr/browser-flow-handle-per-tab.md) requires. The same initiating RP
session and Rails browser binding are required on both GET and POST. GET remains read-only, uses
`no-store` and `no-referrer`, and renders a real form outside Inertia page history. Governance
reconstructs the result reference under a dedicated server-side HMAC key from the attempt and
candidate digests and checks it against the stored digest. The CSRF-protected POST carries
`flow_id`, `flow_version`, and `result_ref` in its body. A committed or refused operation returns
to a clean provider URL. The raw attempt and result references stay out of public URLs, server-side
persistence and audit fields.

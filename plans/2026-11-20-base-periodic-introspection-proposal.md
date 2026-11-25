# Approval request: Base App and Org periodic token introspection

**Status:** Proposed, awaiting owner approval  
**Date:** 2026-11-20

## Decision requested

Approve adding one encrypted Access Token table to each Governance RP database
(`rp_base_app` and `rp_base_org`) so Base can use RFC 7662 for periodic session checks.
Keep Visa's `POST /oidc/session_status` for logout outcome checks while that design is pending.

## Problem

Base now commits sign-in after the authorization code exchange and ID Token validation without
calling `session_status`. Protected browser and API requests still use that private endpoint for
periodic checks. Visa already provides RFC 7662 introspection, which requires the token value.
Governance currently discards the Access Token after the exchange. The RP cookie, ID Token and
`sid` cannot serve as the Access Token for this lookup.

## Proposed change

- Retain the Access Token received in the existing code exchange. Atomically commit its encrypted
  value alongside the RP session in the same realm's PostgreSQL transaction. Keep it out of
  browser cookies, URLs, logs and diagnostics. Use the existing Rails application encryption
  mechanism and restrict decryption to the server-side process that performs the check.
- Read `introspection_endpoint` from Visa Discovery. Verify the configured issuer and allow only
  the realm's configured HTTPS origin. Send the Access Token in the form body and authenticate
  with `private_key_jwt`. Preserve the existing timing and coordination of periodic checks.
- Restrict the token to this use. Delete its record on local revocation, or collect expired records
  after the existing bounded access deadline. This proposal introduces no Refresh Token storage
  or renewal.
- Switch periodic checks after the Access implementation is deployed and verified for both realms.
  Sessions created before the cutover have no stored token. Allow them only until their existing
  deadline, then require a new sign-in.

### Proposed database shape

**Before:** Each realm has its own `rp_sessions` table. Neither realm stores an Access Token for
periodic introspection.

**After:** Add `rp_session_access_tokens` in each of the two RP databases.

| Column | Definition | Source |
| --- | --- | --- |
| `rp_session_id` | Required, unique foreign key to the local `rp_sessions.id`, with deletion cascading from the session | The committed Base RP session |
| `access_token` | Required text, encrypted by Rails before writing | The token returned by Visa for this authorization code exchange |
| `purge_after` | Required timestamp, indexed for cleanup | The already-computed Base protected-access deadline |

The migration adds empty tables without backfilling or rewriting existing session records.
App and Org retain separate storage and credentials.

## Alternatives

- **Valkey with encryption and TTL.** This avoids a PostgreSQL schema change. It creates a second
  write boundary, so a session can commit while its token write fails or disappears during recovery.
  Base would have to preserve the hard deadline and require a new sign-in if the token is missing.
- **Defer the cutover.** This preserves current behavior and leaves periodic rechecks on the
  private Visa endpoint until server-side token storage is approved.

## Acceptance criteria

- App and Org sign-in succeeds when introspection is unavailable. Browser and API authentication
  use only the owning realm's token for periodic checks.
- An active reply preserves the existing deadline. Refuse a stale reply or one with mismatched
  issuer, client, subject or session binding. A concurrent local revocation wins over an active reply.
- An inactive reply ends the checked Base session, including when a newer session exists in another
  tab. The newer session remains intact.
- During an outage, an established session works immediately before its existing deadline and
  requires a new sign-in at and after it. The deadline is never extended.
- The logout outcome endpoint continues to distinguish cancellation, confirmed stop and unknown.
  Expired token records are removed and token values stay out of browser responses and logs.

References: [RFC 7662 §2](https://www.rfc-editor.org/rfc/rfc7662.html#section-2),
[Access ADR on standards-only OP and library-based RPs](../../umaxica-apps-cosmos-access/adr/standards-only-op-and-library-based-rps.md).

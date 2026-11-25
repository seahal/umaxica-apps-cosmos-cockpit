# Owner Reply: Periodic Refresh Instead of Access-Token Introspection (2026-11-20)

Reply to the approval request "Base App and Org periodic token introspection" (2026-11-20).

## Decision

**Not approved as proposed.** Visa access tokens live about five minutes plus 30 seconds
(`OIDC_ACCESS_JWT_TTL` in Access). Introspecting a stored access token answers `active: false` for
every check after that, cannot tell "stopped" from "expired", and the proposal stores no refresh
token to obtain a new one. `session_status` works today only because it asks about the Visa root.

**Approved instead: periodic refresh.** A successful DPoP-bound refresh at Visa's token endpoint
proves the Visa root and grant are still active; `invalid_grant` proves they were stopped. This uses
only OAuth 2.0 and matches the existing decisions: G2 (Base accepts and stores refresh tokens), A3
(Visa does not rotate OAuth refresh tokens; the refresh token is bound by client authentication, not
by the original DPoP key), and "Visa tokens stay on the RP server"
(`../umaxica-apps-cosmos-access/adr/standards-only-op-and-library-based-rps.md`). Introspection is
not on the required path.

Kept from the proposal: one encrypted token table per realm in the RP database, written in the same
transaction as the RP session, never in cookies, URLs, logs or diagnostics, deleted with the
session, purged after expiry; sessions created before the cutover run only until their existing
deadline; `session_status` stays for logout outcome checks until that design is settled.

## Prompt for Codex (umaxica-apps-cosmos-governance)

```text
Replace Base's periodic Visa checks with periodic refresh, keeping the current architecture.
Read plans/2026-11-20-periodic-refresh-instead-of-introspection.md (this file) and
../umaxica-apps-cosmos-access/plans/2026-11-20-fapi-conformance-work-orders.md (C3, C4, G2).
Do not push. Preserve unrelated uncommitted work. Follow AGENTS.md.

Storage (rp_base_app and rp_base_org, separately):
- New table rp_session_refresh_tokens: rp_session_id (required, unique, FK to rp_sessions with
  ON DELETE CASCADE), refresh_token (required text, Rails-encrypted before write),
  refresh_expires_at (required timestamptz, indexed, from Visa's refresh_token_expires_in).
  Empty table; no backfill. Commit it in the same transaction as the RP session at sign-in.
- Never place the refresh token in cookies, URLs, logs, diagnostics or browser responses.
  Delete on local revocation; purge rows past refresh_expires_at or after their session ends.

Sign-in (G2): accept refresh_token and refresh_token_expires_in in the code exchange response in
app/adapters/base_fapi_visa_client.rb instead of rejecting a response that contains refresh_token.
Sign-in still commits from the code exchange and ID Token validation alone.

Periodic check (replaces POST /oidc/session_status for liveness):
- Keep the existing trigger (bounded deadline nearing) and the existing coalescing so one process
  refreshes per session at a time.
- Request: grant_type=refresh_token to the token endpoint read from Visa discovery (G1), with
  private_key_jwt client authentication and a DPoP proof; on 400 use_dpop_nonce retry once with
  the nonce. The DPoP key may differ from the one used at sign-in.
- 200: set the next confirmation deadline to the new access token's expiry, capped by Base's own
  idle and absolute limits and by refresh_expires_at; never extend beyond them. Do not store the
  new access token (Base calls no Visa API). If Visa returns a different refresh token, store it
  atomically; do not expect rotation.
- 400 invalid_grant: Visa stopped the grant or root. End that Base session (existing tombstone
  path); a newer session in another tab stays intact.
- 401 invalid_client: configuration fault. Do not extend; raise an operational alert.
- 5xx, timeout, unreachable: do not extend; the session works until its existing deadline, then
  requires a new sign-in.
- A concurrent local revocation wins over a successful refresh.

Cutover:
1. Ship storage and sign-in capture while checks still use session_status.
2. Switch periodic checks to refresh after Access confirms the prerequisites below.
3. Sessions without a stored refresh token keep their existing deadline only, then re-sign-in.
4. Keep session_status only for logout outcome checks (cancelled, stopped, unknown).

Prerequisites in Access (verify, do not assume):
- A refresh after the Visa root is stopped is refused with invalid_grant, for App and Org
  (add the test in Access if it does not exist).
- OAuth refresh tokens are not rotated and are not pinned to the original dpop_jkt (A3).
- DPoP is required at refresh (A8).
- Base's client registration allows the refresh_token grant.

Tests (App and Org): sign-in succeeds with and without refresh support from Visa; refresh success
keeps the deadline within the caps; invalid_grant ends only the checked session; outage keeps the
session just before, at and after its deadline as specified; use_dpop_nonce retry; DPoP key change
between sign-in and refresh still succeeds; token values never appear in responses or logs;
expired rows are purged. Run bin/rubocop and the affected tests; report pre-existing failures.
```

# Overnight Run — Governance (2026-11-20)

The owner is asleep. Work through the steps below in order, in this repository only. Do not push.
Preserve unrelated uncommitted work. Follow AGENTS.md and the rules it routes to. Commit each item
separately with a message that says why.

## Prompt

```text
Work in umaxica-apps-cosmos-governance. Run the steps in order; finish, test and commit one before
starting the next.

Step 1 — G1: read Visa endpoints (PAR, token, JWKS, end_session) from Visa's discovery document
  instead of fixed paths in app/values/oidc/acme_service_origin.rb; the document's issuer must equal
  the configured issuer; bounded cache; fail closed when unavailable.
  Source: plans/2026-11-20-fapi-conformance-work-order.md (Part 3).

Step 2 — G3: client assertions carry iss, sub, aud (Visa issuer as a string), jti, exp, iat and no
  custom payload typ claim. Access changes its verifier the same night (A1); if Base sign-in breaks
  between the two, record it in the report rather than adding compatibility.

Step 3 — First half of periodic refresh, from
  plans/2026-11-20-periodic-refresh-instead-of-introspection.md: add rp_session_refresh_tokens in
  rp_base_app and rp_base_org (encrypted, unique per session, cascade delete, refresh_expires_at),
  accept refresh_token and refresh_token_expires_in in the code exchange (G2) and store them in the
  same transaction as the RP session. Periodic checks STAY on session_status tonight; do not switch
  them to refresh until Access confirms its prerequisites (no rotation, no dpop_jkt pin, DPoP at
  refresh, refused refresh after a root stop).

Do not start tonight: switching periodic checks to refresh, step-up via PAR (two-step is on hold),
anything Org-only beyond keeping App and Org storage symmetric, Back-Channel Logout, the shared RP
client.

For every step: tests for success, refusal and boundaries; bin/rubocop; the affected tests; migration
rules in generic/migrations.mdc (new empty tables, no backfill). Separate pre-existing failures from
new ones. If a decision is needed that the documents do not cover, stop that step, write the question
into a docs/backlog file, and move on.

Morning report (write it to evidence/ as well): per step what changed, commits, tests with results,
what is left and why, and every question for the owner.
```

# FAPI 2.0 / OIDC Conformance — Governance Work Order for Codex (2026-11-20)

Copy of the Governance part of
`../umaxica-apps-cosmos-access/plans/2026-11-20-fapi-conformance-work-orders.md`, which is the
source of truth if the two differ. Policy (owner, 2026-11-20): keep the current architecture and
reshape Base (RP) and Visa (OP) in place until they satisfy OAuth 2.0, FAPI 2.0 Security Profile
Final and OpenID Connect 1.0. Findings and decisions:
`../umaxica-apps-cosmos-access/plans/2026-11-20-fapi-oidc-conformance-gap-review.md`.

## Part 1 — Shared contract (both repositories must match)

| #   | Contract                                                                                                                                                                                                                                                   | Visa (Access)                                                                             | Base (Governance)                                                    |
| --- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| C1  | Client authentication is `private_key_jwt` only. The assertion carries `iss`, `sub` (= `client_id`), `aud`, `jti`, `exp`, `iat`; **no custom payload `typ` claim**. `aud` is Visa's issuer identifier as a **string**.                                     | Accept only that; reject an `aud` array or any other value; do not require `typ`.         | Send exactly that.                                                   |
| C2  | Every authorization request goes through PAR (`request_uri` only at the authorization endpoint).                                                                                                                                                           | Refuse any authorization request without a PAR `request_uri`, for every client and realm. | Use PAR for sign-in and for step-up.                                 |
| C3  | DPoP is mandatory at PAR binding (`dpop_jkt`), token issuance (code and refresh) and every use of a Visa access token (userinfo, sensitive admission APIs). Bearer tokens are never issued or accepted for OAuth clients.                                  | Enforce.                                                                                  | Send DPoP everywhere it talks to Visa.                               |
| C4  | Refresh tokens are not rotated. A refresh needs client authentication and a valid DPoP proof; the new access token is bound to that proof's key; the refresh token is bound by client authentication, not by the original `dpop_jkt` (RFC 9449 section 5). | Implement.                                                                                | Accept and store refresh tokens server-side; refresh with C1 + DPoP. |
| C5  | Visa tokens stay on the RP server; browsers and apps get only the RP's own session cookie.                                                                                                                                                                 | —                                                                                         | Keep as today.                                                       |
| C6  | Endpoints are read from Visa's discovery document, and the document's `issuer` must equal the configured issuer.                                                                                                                                           | Discovery stays accurate.                                                                 | Read endpoints from discovery; no hard-coded paths.                  |
| C7  | Step-up re-authentication is a PAR request with `prompt=login` and the essential `acr` claim (`https://visa.umaxica.app/acr/reauthentication`).                                                                                                            | Accept step-up on the PAR path.                                                           | Send step-up through PAR.                                            |
| C8  | No public clients.                                                                                                                                                                                                                                         | Remove public-client support.                                                             | —                                                                    |

---

## Part 3 — Prompt for Codex in `umaxica-apps-cosmos-governance`

```text
Reshape Base (Governance as RP of Visa) so that it satisfies FAPI 2.0 Security Profile Final client
requirements and OpenID Connect 1.0, keeping the current architecture. Do not redesign the
sign-in flow, the browser session cookie, or Visa's tokens staying on the server.

Read first: AGENTS.md (and the rules it routes to), plans/2026-11-20-fapi-conformance-work-order.md
in this repository, and the shared contract in
../umaxica-apps-cosmos-access/plans/2026-11-20-fapi-conformance-work-orders.md (Part 1).

Work items (do not push):

G1/C6  Read Visa's endpoints (PAR, token, JWKS, end_session) from its discovery document
       (/.well-known/openid-configuration) instead of fixed paths in
       app/values/oidc/acme_service_origin.rb; require the document's issuer to equal the
       configured issuer; cache with a bounded lifetime; fail closed when unavailable.
G3/C1  Client assertions: drop the custom payload typ claim; aud is Visa's issuer as a string.
       Coordinate: this must ship together with Access item A1 or after it.
G2/C4  app/adapters/base_fapi_visa_client.rb: accept refresh_token in the token response, store it
       server-side only (never in a browser cookie), and add refresh with private_key_jwt + DPoP
       (same nonce retry as code exchange). Do not expect rotation; tolerate an unchanged refresh
       token. The DPoP key may rotate without discarding refresh tokens.
C7     Step-up: change app/operations/rp_step_up_start_issuer.rb (used by
       base/{app,org}/verifications_controller.rb) to push the request through PAR with
       prompt=login and the essential acr claim, then redirect with client_id and request_uri only.
Cleanup  Check app/controllers/concerns/oidc_sso_initiator.rb (included by oidc_rp_sign_entry and
       base_fapi_callback): remove any non-PAR authorization request it still issues; remove the
       module if nothing needs it.

Already conformant — do not regress: PAR, PKCE S256, DPoP with use_dpop_nonce retry,
private_key_jwt, iss/state/nonce checks, ID Token verification.

Tests: discovery success, issuer mismatch, unavailable discovery; assertion aud as string; token
response with and without refresh_token; refresh success and DPoP nonce retry; step-up via PAR.
Run bin/rubocop and the affected tests; report pre-existing failures separately.

Out of scope: Back-Channel Logout, sign-out redesign, extracting a shared RP client, press/sphere.

Report: per item what changed, tests run with results, anything left and why. Preserve unrelated
uncommitted work.
```

---

## Order and coordination

1. Access A1 and Governance G3 together (assertion contract), then Access A8 and Governance G2 (DPoP
   and refresh), then the rest in any order.
2. Governance G1 is independent and can run first.
3. When both are done: stand up staging and run the FAPI2 OP and RP plans of the conformance suite
   (owner to define staging).

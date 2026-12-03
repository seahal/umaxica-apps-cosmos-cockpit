# Session management

Applies to session establishment, pending sign-in and revocation on every supported surface.

- SESSION-1: A successful session-establishment result means committed session authority; pending
  sign-in and recorded authentication evidence do not masquerade as an issued session.
- SESSION-2: Cookies, current-resource state and success audit follow the committed establishment; a
  refusal or failed transaction does not produce success state.
- SESSION-3: Root-login cooldown uses the root-login establishment anchor, not refresh, step-up or
  RP connection times; refusal does not disclose account existence or the remaining interval.
- SESSION-4: Issuance and revocation failures remain failures; database errors are not treated as
  absent sessions or successful revocations.
- SESSION-7: Across all surfaces, application-signed and encrypted messages accept JSON only.
  Authenticated Marshal payloads are refused without a legacy-reader fallback
  ([message serializer configuration](../../config/application.rb)).
- SESSION-8: Base App and Base Org each expose a neutral `GET /sign` / CSRF-protected `POST /sign`
  entry, `GET /sign/interruption`, and `GET /oidc/callback`. PAR, authorization code with PKCE S256,
  private_key_jwt and DPoP protect the token exchange. The client assertion identifies the client in
  `iss` and `sub`, uses the Visa issuer as a string `aud` and carries `jti`, `exp` and `iat`.
  Browser-bound state, issuer, nonce, the verified ID Token and account eligibility gate the
  callback. The ID Token JTI is consumed once. The callback commits the corresponding RP session
  without a Visa session-status check, then returns 303 with `Cache-Control: no-store` and
  `Referrer-Policy: no-referrer`. The browser receives only the RP's own session cookie. Base
  sign-out starts from a CSRF-protected header POST. Visa provides the confirmation. The completion
  remains on Base. After successful sign-out, Base App links to its shared sign-up and sign-in entry
  with the same region. The completion follows the
  [bounded sign-out ADR](../../adr/first-party-sign-out-op-commit-and-backchannel-logout-for-separated-rp-stores.md).
- SESSION-9: Each Base RP `POST /oidc/closures` endpoint has no browser-session or CSRF dependency.
  It accepts only a verified Visa PS256 Logout Token for that cell's fixed client, commits its
  replay receipt, `sid` tombstone, and matching local session revocations in that cell's own
  database, then returns 200. Persistence and JWKS dependency failures return 503; conflicting reuse
  of a JTI returns 409.
- SESSION-10: Base App and Base Org protected browser and API requests enforce the existing session
  deadline. A successful on-demand Visa refresh can extend it within the limits in SESSION-12. A
  confirmed grant failure ends the session. An unavailable refresh grants no extension. Governance
  Base API calls use a distinct short-lived PS256 bearer derived from and checked against the
  caller's active RP session. Tech browser OIDC sign-in remains disconnected, while its capability
  API uses the Governance bearer.
- SESSION-11: Base App and Base Org obtain PAR, token, JWKS and end-session URLs from the configured
  Visa issuer's OpenID Provider discovery document. Require an exact issuer match and HTTPS
  endpoints on the configured origin. Cache a validated document for up to five minutes. Reject
  operations that need discovery if no valid cached or current document is available. Base App and
  Base Org verify Visa tokens only with PS256 keys. An otherwise valid Visa JWKS may include public
  keys for other algorithms, but only PS256 keys are cached for verification. A JWKS without a PS256
  key or with private key material is invalid.
- SESSION-12: Base stores a Visa refresh credential only when the code exchange includes a valid
  refresh token and lifetime together. Encrypt it in the owning RP database and commit it with the
  RP session. Remove it when revoked or expired. An arriving request at or after its existing
  deadline uses a private-key authenticated OAuth refresh with DPoP. A successful refresh can extend
  liveness only to the minimum of the Visa access expiry, Base session absolute expiry and stored
  refresh expiry. Visa also caps its expiry by root idle and absolute limits. Missing or expired
  credentials, outages, and client-authentication failures grant no extension. `session_status`
  remains for logout outcomes.

- SESSION-13: A Base App Client with a REQUESTED withdrawal preparation remains eligible for normal
  sign-in under the same account, proof, and authentication epoch checks.
- SESSION-14: Base App discloses confirmed withdrawal only on the browser callback after validating
  the attempt, verified Visa token, and current authentication epoch. A deactivated Client's
  protected requests fail and revoke the presented Base App session and refresh credential. The
  browser clears RP credentials without redirecting to the retired ceremony.
- SESSION-15: For Base App and Base Org, a confirmed Visa stop expires the original RP's access,
  refresh and session cookies and clears origin storage when no newer RP session cookie is present.
  A delayed return that sees a different session cookie preserves that newer session and omits
  cookie and browser-storage cleanup.
- SESSION-16: Base App and Base Org return HTTP 503 with the same plain-text retry message when an
  observed Access dependency failure blocks the start of OIDC sign-in, step-up verification or the
  Visa logout handoff.

Sources: [root-login boundary](../../adr/root-login-establishment-boundary.md),
[session issuance rule](../../.agents/harnesses/rules/project/session-issuance.mdc). Implementation
paths and test inventory remain in those sources; this list records no test result.

## Base App Step-Up

- The Base App session inventory asks for confirmation before submitting either sign-out action.
  Cancel leaves all sessions unchanged.
- Ending other sessions requires current Step-Up evidence for one-session and all-session actions.
  The current-session list remains accessible with the signed-in session. The inventory's signed
  target references are excluded from Inertia page objects and history.
- Verification uses a validated return destination. Cancelling does not start a ceremony, and a
  refused session mutation requires a new submission after verification.

# Base browser session secrets in internal API tokens

Status: Issuer/verifier regression tests pass: `rp_session_id` is integer `session.id` and rejects non-integer, nonpositive, and signed-bigint-overflow values (2026-11-24). Repository-wide verification remains open: the Rails suite was interrupted at 4,504 runs, 21,282 assertions, 34 failures, and 1,501 errors; RuboCop reports 59 repository offenses and direct Brakeman reports four weak `Unscoped Find` warnings.

The credential exposure described here has high impact if an internal API token is disclosed. The
2026-11-18 source review did not observe a disclosure or establish production exposure.

## What crosses the boundary

The Base APP and ORG OIDC callback puts the RP session's `public_id` in the browser's session
cookie. Base authenticates that value against an active session on its writer and checks the issuer,
client, realm, principal and authentication evidence. The issued session has a one-hour lifetime.
[Callback, lines 25 and 155–162](../../app/controllers/concerns/oidc_callback.rb) ·
[Browser authentication, lines 287–311](../../app/controllers/concerns/browser_rp_authentication.rb)
· [Session lookup, lines 48–65](../../app/services/base_rp_session_authenticator.rb)

Before the 2026-11-24 change, the Governance API token issuer also put that same value in the
signed JWT's `rp_session_id` claim.
The Membership client sends that token to the authority in an Authorization header. The token
recipient can read the claim. A disclosure of even an expired API token can therefore expose a
browser credential while the underlying session remains active. The five-minute API lifetime and
audience check still apply to API authentication.
[Claims, lines 34–52](../../app/operations/base_api_authority_token_issuer.rb) ·
[Membership client, lines 46–62](../../app/adapters/membership_authority_client.rb) ·
[API token lifetime](../../app/values/base_api_authority_token_profile_registry.rb) ·
[API verification and live-session check](../../app/adapters/base_api_authority_token_verifier.rb)

## Prior decision request (resolved 2026-11-24)

Evaluate separate values for the browser's session secret and the API's session reference. Any
design should preserve current-session lookup and revocation for both Base realms. Review existing
token collectors, diagnostics and retention with their owners to establish who could read the claim
and for how long. A migration would need an explicit policy for active sessions and tokens.
[Base API authority decision](../../adr/base-api-authority-governance-issued-token.md) ·
[Administrative lock and revocation](2026-11-18-administrative-lock-session-revocation.md)

## 2026-11-20 review follow-up

Static review of `e616456d9cda9fbe525b602c53b429a3595d0f72` with local changes. Deployment reachability, runtime exploitation and remediation were unverified.

### Browser credential in API token

High priority, medium difficulty with access to an internal API token. A five-minute API JWT contains the same session identifier used as the browser credential. The underlying browser session can last an hour. Separate the API reference from the browser credential. [base_api_authority_token_issuer.rb](../../app/operations/base_api_authority_token_issuer.rb). [base_rp_session_authenticator.rb](../../app/services/base_rp_session_authenticator.rb).

## 2026-11-23 selected remediation disposition

The current schema supports a non-secret integer session primary key, and the internal issuer and
verifier can use it without a migration or Access/Visa change. The proposed claim is
`{"rp_session_id":12345}`; the browser cookie remains the 21-character `public_id`. The exact
before/after shape was submitted for the explicit approval required by
`generic/data-shape-design.mdc`. No issuer, verifier, test or token-contract changes have been
made at that point.

## 2026-11-24 implementation disposition

The issuer now places the session row's integer `id` in `rp_session_id`; the verifier accepts only
positive signed-`bigint` JSON integers and selects the active session by `id` in its realm's writer.
The browser cookie path remains based on `public_id`. App and Org protocol tests cover the new
claim type, old public-ID/string values, malformed values, both realm profiles, and revocation.
No database migration or Access/Visa change was made. These Rails tests could not run because the
configured PostgreSQL socket was unavailable.

The string and integer token shapes are intentionally incompatible. Deploy the issuer and verifier
together without mixed-version request routing; no dual-shape compatibility path is retained.
The new verifier rejects an old string claim immediately; an old verifier may still accept it
until its existing five-minute lifetime expires.
Verification details: [2026-11-24 remediation evidence](../../evidence/2026-11-24-security-audit-remediation-F5K2.md).

# Governance Base FAPI overnight verification

Date: 2026-11-20 JST. Implementation head: `8a585078c`. Local commits only.

| Step          | Change                                                                                                                                                                                                                                                                                  | Verification                                                                                                                                                                                                                  |
| ------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1, G1         | `31d29920b`: use Visa Discovery for PAR, token, JWKS and end-session endpoints. Require exact issuer and same HTTPS origin. Cache verified metadata for at most five minutes.                                                                                                           | 36 tests, 392 assertions pass. Covers invalid and unavailable discovery, callback, RP logout and receiver regressions.                                                                                                        |
| 2, G3         | `e6eb435ba`: send the six C1 assertion claims with a scalar Visa issuer audience. Removed the private payload type after the Access verifier was confirmed.                                                                                                                             | 18 tests, 235 assertions pass. The baseline Org assertion test used the wire kid alias for local lookup and failed signature verification. The test now checks the alias and verifies with the corresponding local PS256 key. |
| 3, G2 capture | `8a585078c`: add empty encrypted refresh-token tables to both RP databases. Accept an optional complete refresh pair at code exchange and store it in the same transaction as the RP session. Revoke locally and purge expired credentials. Periodic checks still use `session_status`. | 59 tests, 727 assertions pass. Includes App/Org browser-request and cookie integration, encrypted storage, absent and malformed credentials, rollback, retention, status deadlines and logout regressions.                    |

Ran targeted `bin/rails test` and `bin/rubocop`. Changed Ruby files passed RuboCop. Whole-repository
RuboCop still reported 41 unrelated offenses. Rails migrations and schema dumps succeeded for both
isolated RP test databases. The global schema drift task stopped on the unrelated Zenith HMAC
definer role mismatch. No live cross-repository sign-in or browser UI was verified during this run.

The plan keeps periodic refresh activation and Back-Channel Logout on hold. Open rollout question:
when should Access enable Base refresh issuance and redemption? Access currently omits the refresh
pair on Base code redemption and refuses Base refresh. The Governance storage will stay empty in
that configuration. Access verified stopped-root rejection using refresh-capable confidential
clients in both realms. Before changing Base's periodic checks, verify issuance, DPoP and rejection
after a stop with the actual Base App and Org registrations.

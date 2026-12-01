# Display Snapshot shared-key typing audit

This review supersedes the dedicated-key design in `2026-11-30-display-snapshot-jwks-DSJ1.md`. The
inventory was made before changing Snapshot signing. Scope is the two Rails worktrees and the
checked-out Jump Gateway inbound verifier, which also consumes Base JWKS.

| Verifier or family                                            | Expected protected typ at audit                                                                                                                                                                             | Issuer and audience                                                     | Algorithm |
| ------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------- | --------- |
| Governance RFC 9068 access codec                              | `at+jwt`, required before key lookup                                                                                                                                                                        | Both, configured issuer and resource audience                           | PS256     |
| Governance Base API authority                                 | `umaxica-base-api+jwt`, required before key lookup                                                                                                                                                          | Both, authority profile and resource audience                           | PS256     |
| Governance legacy anonymous Preference                        | `JWT`, required but shared with Jump, a blocker                                                                                                                                                             | Both, realm issuer and audience                                         | PS256     |
| Governance OIDC state                                         | `umaxica-oidc-state+jwt`, required before key lookup                                                                                                                                                        | Both, client and state audience                                         | PS256     |
| Jump inbound gateway and Rails Jump codecs                    | `JWT`, required before verified claims; gateway also checks it before fetching                                                                                                                              | Both, registered origin and destination/service origin                  | PS256     |
| Access OIDC client assertion                                  | `oidc-client-assertion+jwt`, but also allowed absent and generic `JWT`, a blocker                                                                                                                           | Both, registered client ID and configured client issuer URL             | PS256     |
| Access email registration answer and Client Auth API response | `registration-answer+jwt`, `base-auth-api-response+jwt`, exact before JWKS lookup                                                                                                                           | Both, registered Base/Auth origin or request audience                   | PS256     |
| Access settings social link handoff                           | `settings-social-link-handoff+jwt`, exact after opening the authenticated envelope and before JWKS lookup                                                                                                   | Both, fixed sender and recipient                                        | PS256     |
| Access passkey, social, and Step-Up ceremony codecs           | Exact grant/result type before key lookup (including `passkey-ceremony-grant+jwt`, `passkey-ceremony-result+jwt`, `social-ceremony-grant+jwt`, `step-up-ceremony-grant+jwt`, `step-up-ceremony-result+jwt`) | Both, ceremony phase pins issuer and recipient                          | PS256     |
| Snapshot in both applications                                 | `umaxica-display-snapshot+jwt`, exact before resolving the key                                                                                                                                              | Realm only at audit; issuer and reader audience required before sharing | PS256     |

Other audited paths do not accept the Governance shared keyset as their verification authority. Visa
ID, access and logout tokens and activation proofs resolve Access OP keys, with issuer, audience and
pinned algorithms. FAPI ID tokens require `id-token+jwt`; the legacy non-FAPI OP ID reader does not
require a type and stays outside the shared-key boundary. Refresh credentials are opaque.
Access-issued Client Auth API requests, registration handoffs and credential records use Auth or
Visa keys with exact protected types and issuer/audience checks. PAR uses the typed client assertion
and sender-bound `dpop+jwt`; DPoP and DBSC proof keys are bound to the respective sender/device and
are not a JWKS token-signing authority. Entra, Google and Apple provider verifiers use their
respective provider keys. Unverified decodes used only for choosing a pinned verifier or inspecting
a previously verified stored record are not signature-verification entry points.

## Resolution and verification

Governance HEAD `f5584d1eff0d723117353e2ea97db59dc0e215e8`, Access HEAD
`74fb23889174d30fb4ee2c61249a5975f142b777`, both uncommitted hotfix worktrees.

- The legacy Preference codec now requires `umaxica-preference+jwt`. The old generic type has no
  compatibility path. Access client assertions require `oidc-client-assertion+jwt` and reject
  missing or generic types. The direct Jump decode helpers now validate the exact header as well as
  the normal caller-side check. The checked-out Gateway requires exact type independently.
- Snapshot uses the active shared Governance kid on App, Com and Org. App and Org publish the same
  existing JWKS. Com has no public JWKS. No `DISPLAY_SNAPSHOT_*` configuration is read. A test Rails
  process explicitly stripped all such variables and booted with no dedicated registry entries.
- Governance ran `RAILS_ENV=test PARALLEL_WORKERS=1 bin/rails test --seed 29567` for the Snapshot
  codec, Base well-known JWKS, Tech Snapshot, Jump issuer JWKS, Preference claims, JWT registry and
  Base Experience cutover tests. 62 tests and 526 assertions passed. Access ran the same command for
  the Snapshot presentation, Base RP JWKS client, OIDC client assertions, settings passkeys, step-up
  passkeys and Visa resolution tests. 65 tests and 367 assertions passed. The tests include real
  same-key signatures and typed verifiers, including negative tests on both sides of the Snapshot
  boundary.
- Scoped `bin/rubocop` passed (12 Governance and 10 Access Ruby files). `git diff --check` passed in
  both worktrees. The requested Brakeman command reported zero warnings in Access and the same five
  existing warnings in unchanged Governance files. No full suite or KMS traffic test was run.
- Both development servers were restarted via `direnv exec . env SKIP_DB_PREPARE=1 bin/dev`. No
  credentials or environment files changed. Chromium used an ephemeral context and loopback HTTPS
  for writes. Two Base guest display saves returned 303 and issued a Cookie with the exact type,
  issuer, audience and 300-second validity. Its kid matched both the local and the public read-only
  App JWKS. On the restarted local Access server, the email, TOTP and passkey registration pages all
  returned 200 and displayed the saved English language and dark theme.
- The approval reviewer declined the public-tunnel settings mutation as an external write. No public
  mutation was attempted by the browser test. The public trip was limited to reading the App JWKS
  and the local test proxy was stopped. No token, private key, or environment value was recorded.

The implementation changes the Governance registry/JWKS and Snapshot codec and Cookie concern, the
Preference and Jump codecs, and their tests. Access changes the Snapshot codec/presentation, Base RP
JWKS client and OIDC assertion/Jump verifiers and their tests. The architecture documents and
`docs/runbooks/display-snapshot-key-rotation.md` now refer to the existing Governance JWT rotation
procedure.

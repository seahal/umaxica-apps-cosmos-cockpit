# Base step-up on the FAPI sign-in profile

Status: accepted (owner, 2026-11-20). Author: Claude Code. Codex implements; Claude Code does not
implement this change. Units 4 and 5 are blocked until the Access prerequisite of Q-1 is delivered.

Base App session replacement and purpose display are covered by the
[approved Base App step-up follow-up](../base-app-step-up-session-rotation/spec.md). That follow-up
supersedes this document's same-session and no-refresh clauses for Base App only.

## Relationship to existing records

- Successor of [OP-mediated step-up](../op-mediated-step-up/spec.md) for Base App and Base Org. Its
  acceptance criteria (AC-1 to AC-22) remain the behavioral target unless this spec states a
  replacement. Its implementation units assumed a local Visa and Auth, an Access Token held by the
  browser, and the pre-split token client; those assumptions no longer hold.
- Applies [Governance In-Request Authorization](../../adr/governance-in-request-authorization.md):
  step-up evidence is read from the RP session inside the browser request; no Governance self HTTP
  call carries it.
- Keeps the flow of the 2026-11-03 amendment of
  [OP, Auth, and RP Authentication Responsibility Separation](../../adr/op-auth-rp-authentication-responsibility-separation.md):
  RP → OP (Visa) → Auth → OP → RP. Passkeys are bound to the Auth FQDN (`auth.umaxica.app`,
  `auth.umaxica.org`) as the phishing countermeasure, so the ceremony always runs at Auth.
- Uses the current Base sign-in transport (PAR, DPoP sender key, client assertion, code redemption)
  implemented by `BaseFapiVisaClient`, `BaseFapiLoginStartOperation`,
  `BaseFapiLoginExchangeOperation` and `BaseFapiLoginFinalizer`.

## Purpose

Let a signed-in Base App client or Base Org operator re-authenticate at Auth before a sensitive
operation, and let Governance authorize that operation from the resulting evidence, so that the
step-up protected operations listed in `app/values/step_up_scope_catalog.rb` can succeed again. None
of them has been confirmed working since the Cosmos split.

## Observed current state (2026-11-20, HEAD `53ddd6f4c` with local changes)

Present and reusable:

- Start: `Base::{App,Org}::VerificationsController#create` validates the return target, refuses
  ineligible authentication contexts and calls `RpStepUpStartIssuer`, which locks the RP session,
  writes a pending `rp_step_up_states` row (state, nonce and PKCE digests, encrypted verifier,
  browser binding, return target, `initiating_generation`, 15 minute expiry) and an audit outbox
  row.
- State machine and audit: `RpStepUpStateTransitionWriter`, `RpStepUpDispatchRecoveryOperation` and
  job, `StepUpAuditOutboxWriter`, `StepUpAuditDeliveryJob`, per-cell tables in `rp_base_app` and
  `rp_base_org`.
- Challenge: `VerificationBase#render_step_up_challenge!` (401 with `WWW-Authenticate`) and
  `src/lib/step_up_challenge.ts`.
- Requirement checks: `VerificationBase#require_step_up!`, `StepUpScopeCatalog`,
  `StepUpEvidenceValue` (`auth_time <= now < auth_time + 300`).
- Callback path registration: `/verification/oidc/callback` for both cells in
  `OidcRpSurfaceMap::BASE_STEP_UP_CALLBACK_PATHS` and in Access's `AuthBoundaryAuthorityMap`.

Missing or wrong:

- No callback route. `config/routes/base.rb` routes only `verification`, `verification/cancellation`
  and `verification/completion`; the former `Verification::Oidc::CallbacksController` and
  `RpStepUpCallbackDispatcher` were deleted on 2026-11-13 (`eedf4f51e`).
- Completion and cancellation always raise `AccessOpDataUnavailableError`
  (`app/controllers/base/app/verification/completions_controller.rb:12-20`).
- The start sends a plain front-channel authorization URL without PAR, DPoP or client assertion
  (`app/operations/rp_step_up_start_issuer.rb:179-205`), unlike Base sign-in.
- Class mismatch: Governance requests and checks `urn:umaxica:base:step-up`
  (`app/resolvers/step_up_evidence_resolver.rb:6`), while the accepted class and Access use
  `https://visa.umaxica.app/acr/reauthentication`
  (`../umaxica-apps-cosmos-access/app/values/oidc_authorization_request_metadata_value.rb:9`).
- `StepUpEvidenceResolver` reads the sign-in payload (`access_state.payload`, built from
  `rp_session_authentication_evidences`). That table stores only sign-in evidence and its
  `authentication_context` check allows only `normal`, so the resolver can never see a step-up
  event.
- `StepUpEvidenceVerifier.call` always raises (`app/adapters/step_up_evidence_verifier.rb:23-25`);
  it is the write-boundary recheck of `AvatarOwnershipTransfers::Operation`.
- `available_step_up_methods` blank makes the start raise `AccessOpDataUnavailableError`; the method
  inventory is computed from Governance credential records.

Access side (`../umaxica-apps-cosmos-access`, `dadbae987`, read-only observation):

- The authorization request resolver understands the essential `acr` claim with the reauthentication
  class (`app/resolvers/oidc_authorize_request_resolver.rb:42-47,187`).
- The PAR endpoint does not accept `claims` (`ALLOWED_PARAMETERS`,
  `app/services/oidc_pushed_authorization_request_coordinator.rb:27-30`) and refuses a client
  assertion that carries a step-up expectation (`:54`).
- Not verified: whether Visa issues an ID Token with the class, `auth_time` and `amr` of the
  re-authentication through the FAPI code redemption, and whether it rotates the refresh token.

## Decisions proposed for acceptance

- D-1 Transport: step-up reuses the Base FAPI transport. The start pushes a PAR request through
  `BaseFapiVisaClient#push` with `prompt=login` and the step-up `claims`, then redirects the browser
  to the returned authorization URL. The callback redeems the code through
  `BaseFapiVisaClient#redeem` with the same DPoP sender key and verifies the ID Token as sign-in
  does. No plain authorization URL is built.
- D-2 Class: the only accepted class is `https://visa.umaxica.app/acr/reauthentication`, compared
  byte for byte. `urn:umaxica:base:step-up` is removed from requests, checks and the challenge
  header in the same change (no alias).
- D-3 Evidence storage: a new per-cell table `rp_session_step_up_evidences` (one row per RP session,
  replaced on each installation) holds `acr`, `amr`, `auth_time`, `id_token_jti_digest`, the
  `rp_step_up_state` reference and timestamps, all NOT NULL. Sign-in evidence in
  `rp_session_authentication_evidences` stays unchanged and never satisfies step-up (spec AC-2).
- D-4 Installation: one writer, in one transaction on the cell writer, locks the session, its OP
  session binding and the pending state; rechecks that the session is active, unrevoked, bound to
  the same `sid`, subject, issuer and client as at start, and that the state is still pending and
  unexpired by the database clock; verifies `acr`, `auth_time` freshness, `nonce`, `sid` and `sub`
  from the ID Token; replaces the step-up evidence row; moves the state to its terminal success
  status; writes the audit outbox row. Any mismatch moves the state to a refused terminal status and
  changes nothing else.
- D-4a Single purpose (owner, 2026-11-20): step-up only produces step-up evidence. It never rotates,
  stores or replaces the refresh credential, never changes `visa_status_valid_until`, the OP session
  binding or the sign-in evidence. The step-up redemption returns no refresh token (Access spec
  `specs/base-step-up-op-support/spec.md`, R-5); the redemption parser accepts that for step-up only
  and refuses a step-up response that contains one. The returned access token is discarded without
  storage or logging. Base App and Base Org are delivered together. This supersedes predecessor AC-7
  and AC-14 (rotation at step-up) for Base.
- D-5 Reading evidence: `StepUpEvidenceResolver` reads `rp_session_step_up_evidences` of the current
  RP session from the writer and applies `StepUpEvidenceValue`. `StepUpEvidenceVerifier` performs
  the same check at write boundaries against the session passed in, instead of raising.
- D-6 Completion and cancellation (owner, 2026-11-20): the only completion endpoint is
  `GET /verification/oidc/callback` on each surface. A cancellation at Auth or Visa returns through
  the same callback as an OIDC error response (`error=access_denied` with `state`, as OpenID Connect
  Core 3.1.2.6 defines). The callback correlates `state`, moves the pending state to its cancelled
  terminal status and redirects with 303 to the stored return target, so the user is back on the
  page where step-up began. The return target is the same-RP page that started step-up, never the
  protected mutation, which is not replayed. The `verification/completion` and
  `verification/cancellation` routes and controllers are removed.
- D-8 Method policy on both sides (owner direction, revised 2026-11-20): both sides apply one table
  of acceptable methods keyed by realm and the owner's Security Mode (Access spec R-3); no
  per-operation method list is sent to Access, because standard step-up expresses requirements
  through `acr`, not method lists. Governance refuses the start with guidance when the owner has no
  acceptable method (existing `available_step_up_methods`), Access enforces the table during the
  ceremony, and after redemption Governance rechecks that every `amr` value of the ID Token maps to
  an acceptable method for the current Security Mode, refusing installation otherwise. The `amr`
  vocabulary is the one Access emits at sign-in, recorded in the Access spec's R-3 table.
- D-9 ID Token contract (revised 2026-11-20): the step-up ID Token has the same claim set as the
  Base FAPI sign-in ID Token (`OidcOpIdTokenVerifier::FAPI_REQUIRED_CLAIMS`, plus
  `authentication_epoch` for App) and passes the same FAPI verification without relaxation. The
  installer then checks the step-up values: `acr` equals the class, `auth_time` is fresh, `nonce`
  matches the pending state, and `sid`, `sub` and (App) `authentication_epoch` equal those of the
  current RP session. `jti` is stored as a digest in the evidence row.
- D-7 Self-call receivers: no `/api/v0` receiver reads step-up evidence. Protected Base operations
  that still run behind a self-call receiver become usable only when their page moves in-request
  under the in-request authorization ADR; this spec does not add evidence forwarding.

## Open questions for the owner

- Q-1 Decided (owner, 2026-11-20): Access accepts the step-up `claims` on PAR; that change is done
  in the Access repository as this spec's prerequisite. Still to fix there: the ID Token content
  below, refresh behavior consistent with D-4a, and the `amr` table of D-8 (Access spec R-3, R-5).
  Original question: Access prerequisite: Access must accept the step-up `claims` (or an equivalent
  expectation) on PAR for `base-app-ww` and `base-org-ww`, issue the class and the re-authentication
  `auth_time` and `amr` in the ID Token returned by the FAPI redemption, and state whether it
  rotates the refresh token. Who owns that change, and is it tracked in the Access repository?
- Q-1a Resolved (owner, 2026-11-20): step-up conforms to the published standards instead of a custom
  mechanism. RFC 9470 (OAuth 2.0 Step Up Authentication Challenge Protocol) defines the 401
  challenge; OpenID Connect Core 1.0 defines re-authentication through a new authorization request
  (`prompt=login`, essential `acr` and `auth_time` through `claims`) answered by a new ID Token;
  FAPI 2.0 Security Profile requires PAR for every authorization request of a FAPI client, and
  `base-app-ww` and `base-org-ww` are FAPI clients. D-1 therefore stands, and PAR and code exchange
  stay the only server-to-server calls, as for sign-in. A custom Auth-signed result carried by the
  browser (RP → Auth → RP) was considered and rejected because the standards already cover step-up.
- Q-2 Resolved by D-4a.
- Q-3 Resolved by D-6.
- Q-4 Resolved (owner, 2026-11-20): one step-up stays valid for every protected operation of the
  same RP session while `auth_time <= now < auth_time + 300`. This is the time-window model of OIDC
  `max_age` and RFC 9470; NIST SP 800-63B-4 sets session reauthentication timeouts (AAL2: overall at
  most 24 hours, inactivity at most 1 hour) and leaves per-operation reauthentication to risk
  policy, so 300 seconds is a stricter local choice within it. Binding evidence to one operation
  would need a transaction authorization mechanism outside step-up and is not adopted.
- Q-5 Resolved by D-8 (shared Security Mode table; no per-operation transport).

## Acceptance

Predecessor criteria apply with these replacements. IDs are local to this spec.

- AC-1: From a signed-in Base App session, `POST /verification` with a valid same-RP return target
  sends one PAR request to Visa with `prompt=login` and the step-up `claims`, persists one pending
  state, and redirects the browser to Visa. Base Org behaves the same on its own cell and host.
- AC-2: A callback with a valid code for that pending state installs step-up evidence on the same RP
  session and redirects with 303 to the stored return target. A second callback with the same state
  installs nothing and returns the terminal-conflict response.
- AC-3: After AC-2, two different protected operations of the session pass `require_step_up!`
  without another ceremony while `now < auth_time + 300`; at `auth_time + 300` and after, they get
  the 401 challenge. Boundary instants `auth_time - 1`, `auth_time`, `auth_time + 299`,
  `auth_time + 300` and `auth_time + 301` are tested.
- AC-4: Sign-in evidence alone, however recent, never satisfies `require_step_up!`.
- AC-5: Evidence of one RP session is refused for another session of the same client, for the other
  surface and after logout, Back-Channel Logout or session revocation.
- AC-6: The callback refuses, without installing, each of: unknown, expired or non-pending state;
  browser binding mismatch; issuer mismatch; OP error response; missing code; PKCE or DPoP failure
  at redemption; ID Token with another class, a missing or future `auth_time`, a stale `auth_time`,
  wrong `nonce`, wrong `sid` or wrong `sub`. Each outcome maps to the predecessor outcome categories
  and writes one audit fact.
- AC-7: A Visa transport failure during PAR or redemption leaves the session unchanged, records the
  state as refused or indeterminate per the predecessor contract, and returns the dependency
  response; it never grants step-up.
- AC-8: The only accepted class is `https://visa.umaxica.app/acr/reauthentication`; a request, token
  or challenge containing `urn:umaxica:base:step-up` no longer exists in the source tree.
- AC-9: `StepUpEvidenceVerifier` accepts valid installed evidence at the write boundary of
  `AvatarOwnershipTransfers::Operation` and refuses missing, expired or foreign evidence.
- AC-10: Org Emergency (Standby) sessions are refused at the start and never receive evidence. A
  normal App session established with Secret may start step-up using a previously registered method
  permitted by the current Security Mode and the applicable operation policy. Secret sign-in
  evidence alone never satisfies step-up. This follows the accepted
  [Base Secret contract](../../adr/base-secret-core-contract-precedence.md).
- AC-12: After a successful step-up, the session's refresh credential, `visa_status_valid_until`, OP
  session binding and sign-in evidence are byte-for-byte unchanged (D-4a).
- AC-13: An OIDC error response with a valid `state` (cancellation at Auth or Visa) moves the
  pending state to cancelled, installs nothing and redirects with 303 to the stored return target.
  An error response with an unknown or terminal `state` is refused without a redirect to any stored
  target.
- AC-15: The step-up ID Token passes the unchanged FAPI ID Token verification of sign-in for each
  realm; a token missing any sign-in claim, or with a different `sid`, `sub` or (App)
  `authentication_epoch` than the current session, is refused (D-9).
- AC-16: A sign-out or Back-Channel Logout between start and callback refuses installation, and the
  session's existing refresh credential still refreshes after a successful step-up.
- AC-14: An ID Token whose `amr` contains a method not acceptable for the owner's Security Mode is
  refused at installation (D-8).
- AC-11: No Governance request sends HTTP to Governance during start, callback or a protected
  operation that runs in-request.

## Out of scope

- The Access-side changes of Q-1 (tracked as a dependency, not implemented here).
- Moving IAM, Support and Enforcement pages in-request (in-request authorization ADR, work items 2
  and 3).
- Tech surface step-up and the Tech capability check.
- First-authenticator bootstrap, credential registration and full reauthentication flows.
- Production or external operations.

## Implementation units (after acceptance)

1. Baseline: run the current tests of verification, step-up resolver, start issuer, state transition
   writer, audit outbox and the protected-operation controllers; record the failing set.
2. Class (D-2): replace the constant and every test expectation; update the challenge header.
3. Persistence (D-3): additive migration per cell for `rp_session_step_up_evidences`, model, schema
   dump, constraint tests at the public boundary.
4. Start (D-1): move `RpStepUpStartIssuer` to PAR through `BaseFapiVisaClient`, keeping its locks,
   pending state and audit; keep or replace the encrypted verifier according to the sender-key
   design of sign-in.
5. Callback and installation (D-4, D-6): route, controller per surface, installer operation with the
   transition writer and outbox; remove completion and cancellation per Q-3.
6. Reading (D-5): resolver and write-boundary verifier on the new table.
7. Verification and docs: AC tests above; update `docs/security/step-up-mfa-status.md`,
   `docs/security/step-up-operation-inventory.md`, the affected `docs/mermaid` step-up diagram and
   transition inventory; write one evidence record.

Units 4 and 5 depend on Q-1. Units 1 to 3 and 6 can proceed before Access delivers it; tests for
units 4 and 5 stub Visa at the HTTP boundary with the repository's `OutboundHttpStub`.

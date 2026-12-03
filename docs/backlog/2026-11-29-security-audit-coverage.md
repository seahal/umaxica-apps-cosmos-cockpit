# Security audit coverage and results (2026-11-29)

- **ID:** SEC-2026-11-29-COVERAGE
- **Status:** Source and local verification complete within the limits below; deployment and
  external provider verification remain open.
- **Audit target:** commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus the pre-existing
  uncommitted working tree.
- **Assessment baseline:** OWASP ASVS Level 2, with applicable Level 3 authentication,
  authorization, key-management and privileged-operation requirements. This is not a claim of
  complete standards compliance.

## Result Summary

The audit adds the following independent findings. Existing backlog entries were used as context and
were not counted again.

| ID                                                                                          | Title                                             | Classification            | Severity | Confidence |
| ------------------------------------------------------------------------------------------- | ------------------------------------------------- | ------------------------- | -------- | ---------- |
| [SEC-2026-11-29-01](2026-11-29-security-audit-authentication-surface-verification-gates.md) | Authentication-surface security review gates fail | Insufficient Verification | Medium   | Confirmed  |

Severity totals for new findings: Critical 0; High 0; Medium 1; Low 0; Informational 0.

## Target and Change-state Caveat

The working tree already contained extensive application, test, design and Backlog changes before
this audit. In particular, first-method enrollment, session management, registration and
client-authentication-proof code is uncommitted. File and line evidence describes the audited
working tree, not only the named commit. No inference is made that those changes are released or
deployed.

The review covered Base App, Base Com, Base Org, Tech Org, host-constrained operator mounts,
server-to-server APIs, RP/OIDC flows, credential and step-up workflows, multi-database models,
browser clients, local infrastructure and CI/supply-chain definitions. Secret values, credential
files and local environment overrides were not read.

## Primary Standards Sources

- [OWASP ASVS 5.0.0](https://github.com/OWASP/ASVS/releases/tag/v5.0.0_release), tag
  `v5.0.0_release`, source commit `5cf9b032440be53ce345ab3c130fda46ba1ce7a2`. The official release
  contains 345 requirements: 70 introduced at L1, 183 at L2 and 92 at L3. The L2 baseline therefore
  comprises 253 L1/L2 requirements; only relevant L3 requirements were assessed.
- [OWASP WSTG 4.2](https://github.com/OWASP/wstg/tree/v4.2), especially source-review and testing
  categories 4.1 through 4.12. Active WSTG penetration tests were not performed.
- [OWASP API Security Top 10 2023](https://owasp.org/API-Security/editions/2023/en/0x11-t10/).
- NIST SP 800-63-4, [SP 800-63A-4](https://pages.nist.gov/800-63-4/sp800-63a.html),
  [SP 800-63B-4](https://pages.nist.gov/800-63-4/sp800-63b.html) and
  [SP 800-63C-4](https://pages.nist.gov/800-63-4/sp800-63c.html).
- [NIST SP 800-53 Rev. 5](https://csrc.nist.gov/pubs/sp/800/53/r5/upd1/final), used for relevant AC,
  AU, IA, SC, SI, SA, PT and SR control families rather than an organizational control-tailoring
  certification.
- [NIST SP 800-207](https://csrc.nist.gov/pubs/sp/800/207/final), particularly separate
  authentication and authorization before resource access and the absence of trust based only on
  network location.
- [NIST SP 800-218 SSDF 1.1](https://csrc.nist.gov/pubs/sp/800/218/final).
- [RFC 8725](https://www.rfc-editor.org/rfc/rfc8725), sections 3.1 through 3.12, and
  [RFC 9700](https://www.rfc-editor.org/rfc/rfc9700), sections 2.1 through 2.6.
- [MITRE CWE](https://cwe.mitre.org/), using specific weaknesses only where the observed mistake
  fits.
- [FIRST CVSS 4.0 specification, document 1.2](https://www.first.org/cvss/v4.0/specification-document).
  Severity is qualitative for requirement and assurance findings; no numerical score is assigned
  without a demonstrated vulnerability scenario.
- [Ruby on Rails Security Guide](https://guides.rubyonrails.org/security.html). The fetched guide
  was for Rails 8.1.4.1; the repository uses a pre-release Rails 8.2 line, so source behavior and
  local tests remain authoritative for version-specific behavior.

## Area Coverage

| Area                                     | Confirmed in this review                                                                                                                                                                                                                                                 | Remaining limits                                                                                                                                                                                                                    |
| ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1. Attack Surface                        | Route ownership, public/private authentication modes, host constraints, public protocol endpoints, health/preference/PWA routes and operator-tool mounts were compared with the public-entrypoint contract and tests.                                                    | Internet reachability, DNS, edge rules and every engine-internal route were not exercised. SEC-2026-11-29-01 records uncategorized new public endpoints.                                                                            |
| 2. Trust Boundary                        | Base/Tech surface separation, RP cells, browser versus bearer admission, service-owned data, Jump/Visa/Auth dependencies and proxy middleware were reviewed as separate authorities.                                                                                     | Deployed issuer and redirect registration, Jump's final navigation policy, Cloudflare Access and cross-service event delivery were not verified.                                                                                    |
| 3. Authentication                        | OIDC entry/callback, ID Token claims and replay state, first-method enrollment, passkey/TOTP/email step-up, administrative eligibility and API caller proofs were traced through controllers and operations.                                                             | Real Visa/Auth ceremonies, hardware authenticator attestation, provider-side throttling and production MFA behavior were not tested. Local credential ceremonies owned by Access were outside this repository.                      |
| 4. Authorization                         | Action Policy contexts, explicit private mutations, owner and organization scoping, step-up purpose binding and privileged grants were sampled across browser and API paths.                                                                                             | Not every one of the 360 controller files received a complete behavioral proof. Failed private-mutation review gates are recorded; unauthorized access was not assumed from static warnings alone.                                  |
| 5. Session Management                    | RP session establishment, deadlines, revocation, cookie cleanup, sign-out/cancellation and session inventory mutations were reviewed alongside the session checklist.                                                                                                    | Browser history, multi-tab behavior and real back-channel delivery require live provider/browser evidence. Existing logout and history Backlog entries remain separate.                                                             |
| 6. Token Security                        | Algorithm and key-source allowlists, issuer/audience/type checks, expiry, JTI replay, DPoP/private-key client authentication, short-lived internal bearer tokens and logout-token validation were sampled.                                                               | Cryptographic test vectors across every codec and all key-rotation states were not exhaustively rerun. External signing-key custody and deployed JWKS content were not inspected.                                                   |
| 7. Cryptography and Key Management       | JWT/JWE algorithms, random identifiers, encrypted refresh credentials, blind indexes and development/production key-provider boundaries were reviewed.                                                                                                                   | HSM/KMS isolation, key rotation, destruction, FIPS validation and production key access remain unverified. The existing KMS/development-key Backlog item is not duplicated.                                                         |
| 8. Identity Lifecycle                    | Registration handoff, first credential enrollment, unfinished registration, withdrawal, deactivation, administrative lock and authenticator replacement were compared with accepted lifecycle documents.                                                                 | Identity proofing level selection, account recovery, invitations and reset guarantees owned by Access remain external verification items. No IAL conformance is claimed.                                                            |
| 9. Data Isolation                        | Representative actor, client, organization, membership, avatar and RP-cell queries were checked for ownership and surface scoping; separate database ownership was considered.                                                                                           | Production row-level access, database roles, cross-database replica behavior and exhaustive tenant fuzzing were not assessed.                                                                                                       |
| 10. Input Validation                     | Strong Parameters, structured protocol inputs, URL/redirect handling, upload type/size/key generation, SQL/browser/process/deserialization sinks and request-size controls were sampled. Brakeman results were manually triaged rather than accepted as vulnerabilities. | No fuzzing or active injection testing was performed. Third-party parser internals and every dynamic regexp/query were not exhaustively proven safe.                                                                                |
| 11. Browser Security                     | CSP, CSRF and origin guards, cookie attributes, caching, Inertia history/storage, external redirects, CORS and dangerous DOM/ERB sinks were reviewed.                                                                                                                    | No live browser, deployed response-header, HSTS-preload, compression or storage test was run. Existing deployment and Inertia findings remain applicable until independently closed.                                                |
| 12. Business Logic                       | Enrollment sequencing, one-time/replay transitions, step-up evidence, sign-out, withdrawal and representative owner mutations were checked for replay, races and partial success.                                                                                        | Provider-side business limits, high-value multi-person approval requirements and exhaustive state-machine exploration were not completed.                                                                                           |
| 13. Availability and Resource Management | Request/body limits, rate limiting, health checks, outbound timeouts, response buffering, collection bounds and queue/resource ownership were sampled.                                                                                                                   | No load, saturation, race, memory, connection-pool or provider-cost test was run. Edge quotas and counter-store failure behavior remain deployment concerns already partly tracked.                                                 |
| 14. Privacy and Audit Logging            | Parameter filtering, access-log path scrubbing, application-log redaction, Sentry/OpenTelemetry boundaries, CSP telemetry and durable Chronicle audit ownership were reviewed.                                                                                           | Actual logs, traces, exception payloads, retention, time synchronization, access control and immutable storage were not inspected. No personal data or credentials were collected for this audit.                                   |
| 15. Infrastructure Security              | Container, Compose/Podman, Terraform, development ingress, host/header middleware and production configuration were statically reviewed.                                                                                                                                 | Cloud accounts, IAM, network ACLs, TLS terminators, WAF/CDN, bucket policies, host hardening and the running production middleware stack were not accessed. Production boot remains a separate existing release blocker.            |
| 16. Software Supply Chain Security       | Gem/npm lock sources, Git pins, CI actions, dependency-review and container installation patterns were compared with existing supply-chain Backlog items. The local Ruby advisory database reported no known vulnerable locked gem.                                      | The advisory database was not updated, JavaScript audit was not rerun, and Git/pre-release ancestry cannot be established by `bundler-audit`. No SBOM, signature/provenance or artifact reproducibility verification was performed. |

## Positive Controls Observed

- Surface routes and authentication modes are host- and controller-scoped; the documented default is
  that an unclassified route must be private or denied.
- Browser RP callbacks use state, nonce, exact issuer/client checks, short token lifetimes and JTI
  replay consumption. Back-channel logout has a distinct signed-token boundary rather than browser
  CSRF admission.
- Internal API tokens are audience/realm bound and short lived; receivers re-load current session
  and account authority instead of treating token contents as permanent authorization.
- The repository has explicit security invariant tests for forbidden patterns, public entrypoints,
  operation authorization, redirect targets, CSRF exceptions and read-only GET behavior.
- CSRF, output escaping, JSON-only message serialization, bounded CSP bodies, avatar MIME/size
  limits, redirect validation and structured logging/redaction controls are present in the inspected
  paths.
- Accepted checklists require first-method eligibility to be rechecked under a client lock and
  step-up evidence to be operation, actor, resource, tenant, session and freshness bound.

These controls reduce risk only where their complete call paths and deployed configurations remain
intact; their presence is not a global safety conclusion.

## Local Verification Record

- `bin/rails test test/unit/security test/security`: **224 runs, 4,990 assertions, 8 failures, 0
  errors, 0 skips**. Failures covered forbidden cross-host redirects and a CSRF exemption, read-only
  root response behavior, unclassified `exit` surfaces, four undocumented public routes, three
  private mutations without explicit authorization/review exceptions, and duplicate CSRF guard
  failures. SEC-2026-11-29-01 records the authentication-surface subset. The other failures were not
  silently treated as passing or as proof of exploitability.
- `bin/brakeman --quiet --no-pager`: Brakeman 8.1.1 completed with no scan errors and five weak
  `Unscoped Find` warnings, exiting with status 3. Locations were
  `app/operations/client_withdrawal_export_operation.rb:93`,
  `app/operations/rp_first_method_enrollment.rb:47`,
  `app/operations/rp_passkey_enrollment_candidate_receiver.rb:62`,
  `app/operations/rp_social_link_exchange_operation.rb:24`, and
  `app/queries/client_secret_identity_resolver_query.rb:21`. A tool warning alone was not classified
  as a vulnerability.
- `bun run test`: **62 test files passed and 3 failed; 574 individual tests passed**. Two suites
  could not resolve `@/pages/base/app/identity/withdrawal/sessions/new` at
  `gait/pages/base/app/identity/identity_pages.test.tsx:24` and
  `gait/pages/base/app/identity/identity_pages_interaction.test.tsx:46`. The Inertia suite at
  `gait/entrypoints/inertia.test.ts` also failed before executing tests because its
  `@inertiajs/react` mock does not provide the `http` export used by `src/inertia/surface.ts:170`.
  These are verification failures, not proof of a browser vulnerability.
- `bundle exec bundler-audit check`: `No vulnerabilities found` using the already-installed local
  advisory database. No update was requested; this does not cover current advisories absent from
  that database or the known Git-pin blind spot.

No full Rails suite, live browser test, external dependency-advisory update, production boot,
deployment scan or active provider test was performed. The focused Rails and JavaScript failures
mean that a clean repository-wide security gate was not established.

## Existing Backlog Cross-check

The 108 pre-existing files in `docs/backlog` were inventoried, with detailed comparison against the
November 18 and November 22 security reviews and subsequent disposition entries. Existing items for
administrative revocation, session credentials, registration lifecycle, KMS/development keys,
resource limits, proxy headers, browser storage, logging redaction, mounted tools, dependency
audits, Puma, CI/container pinning and middleware ordering were not recreated merely because their
source patterns still exist. Their historical `open` labels were not treated as proof that the
underlying code remains vulnerable; current source and later implementation notes were checked where
relevant.

## Applicable-out or Externally Owned Requirements

- ASVS V4.3 GraphQL and V4.4 WebSocket requirements are not applicable to the inspected route
  inventory because no GraphQL or Action Cable/WebSocket application endpoint was found. ASVS V17
  WebRTC is likewise outside the implemented feature set.
- SAML-specific requirements are not applicable to the current OIDC/JWT paths. Password reset,
  invitation delivery, local credential verification and identity proofing operations owned by
  Access cannot be certified from this repository.
- Payment, LLM, video and GIS job anti-automation requirements were not applicable to the retained
  route inventory. Avatar upload requirements remain applicable.
- NIST SP 800-53 control selection, system categorization, organizational risk acceptance, physical
  controls and federal records obligations require owner and deployment evidence; this source audit
  does not declare them satisfied or unsatisfied.
- NIST AAL3 hardware non-exportability and FIPS 140 validation cannot be established from
  application source alone. Applicable L3 design expectations were evaluated, but no AAL3/FAL3 or
  FIPS claim is made.
- Production network, cloud IAM/KMS, edge/WAF, storage ACLs, secret access, logging retention and
  real provider SLAs are unverified rather than safe or noncompliant.

## Recommended Remediation Order

1. Resolve SEC-2026-11-29-01 before accepting the affected authentication-surface changes, and rerun
   the failed security invariants so the intended public, authorization and CSRF boundaries are
   mechanically established.
2. Triage any confirmed vulnerabilities recorded by this audit before lower-severity assurance debt,
   giving priority to cross-account, credential or key-compromise paths.
3. Reconcile the remaining redirect, read-only and region-classification failures and the broken
   withdrawal-page and Inertia-mock JavaScript suites, then run the complete relevant Rails and
   frontend gates on a clean change set.
4. Close production-readiness dependencies in the existing Backlog: production boot and database
   provisioning, production key management, external Visa/Jump/Auth trust-path evidence, and
   deployed browser/network/storage controls.
5. Address existing supply-chain and resource-governance items with verified advisory ancestry and
   measured capacity limits rather than relying on scanner-clean output alone.

## Reopening Point

If this review is resumed after the working tree changes, record the new full commit and diff, rerun
the focused security tests, and begin with the failing public-entrypoint and private-mutation
inventories. Then revalidate authentication/token findings against the changed enrollment and
session code before continuing to deployment-only evidence. No audit area is marked safe solely
because it was not reached.

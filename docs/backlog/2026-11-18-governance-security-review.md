# Governance security review, 2026-11-18

**Status** — Awaiting owner decisions. Each linked entry can be considered independently. Priority
reflects the potential impact and the evidence available during this review.

## Findings and decision owners

| Priority or evidence                     | Decision                                                                                                                                                                        | Review entry                                                                                       |
| ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| High                                     | Make an administrative stop effective for existing Base sessions. Establish whether Support can complete emergency revocation.                                                  | [Administrative lock and session revocation](2026-11-18-administrative-lock-session-revocation.md) |
| High                                     | Keep the browser's session secret out of short-lived credentials sent to API receivers.                                                                                         | [Base session credential separation](2026-11-18-base-session-credential-separation.md)             |
| High, development                        | Remove private local settings from the development server's permitted file set. External access depends on ingress.                                                             | [Vite credential-file scope](2026-11-18-vite-development-secret-files.md)                          |
| Conditional identity risk                | Decide where registration completion is enforced. Verify reset, invitation, account changes, token lifetimes and delivery guarantees with the service that owns each operation. | [Registration and Access lifecycle](2026-11-18-registration-and-access-lifecycle.md)               |
| Availability                             | Bound shared key refresh work before Jump return verification.                                                                                                                  | [Jump JWKS refresh](2026-11-18-jump-jwks-refresh-limits.md)                                        |
| Availability and audit integrity         | Define how IP-based limits behave across proxy trust boundaries and counter-store failures.                                                                                     | [Client IP and Valkey](2026-11-18-rate-limit-store-and-client-ip.md)                               |
| Availability                             | Review anonymous probe cost, CSP report batching and the edge admission policy.                                                                                                 | [Anonymous endpoint resource limits](2026-11-18-anonymous-endpoint-resource-limits.md)             |
| Availability, authenticated caller       | Bound organization membership reads and group storage and listing costs.                                                                                                        | [Collection query limits](2026-11-18-collection-query-limits.md)                                   |
| Known vulnerable dependency              | Assess the seven Puma advisories against the actual listener configuration.                                                                                                     | [Puma HTTP server advisories](2026-11-18-puma-http-server-advisories.md)                           |
| Limited disclosure                       | Decide whether callers lacking permission should learn that a candidate account, grant, group or organization exists.                                                           | [Authorization response differences](2026-11-18-authorization-response-differences.md)             |
| Conditional disclosure                   | Restrict the audience for development diagnostics, detailed errors and administrative tools.                                                                                    | [Development ingress and diagnostics](2026-11-18-development-ingress-and-diagnostics.md)           |
| Conditional disclosure                   | Keep source maps containing source text within the intended publication boundary.                                                                                               | [Production source map publication](2026-11-18-production-source-map-publication.md)               |
| Build-time and assurance                 | Reassess the picomatch advisory, Git-pinned dependencies, runtime support and CI enforcement.                                                                                   | [Build dependencies and CI](2026-11-18-build-dependencies-and-ci-controls.md)                      |
| Deployment evidence                      | Confirm effective headers, cookie attributes, compression and bucket access.                                                                                                    | [Browser and storage deployment controls](2026-11-18-browser-and-storage-deployment-controls.md)   |
| Reviewed controls and residual questions | Preserve input-to-sink traces, upload and outbound URL boundaries, and limits of logging and error-data inspection.                                                             | [Input and output boundaries](2026-11-18-input-and-output-boundaries.md)                           |

## Entry points and coverage

The route review covered Base APP, COM and ORG and Tech ORG. The test configuration loaded 450
routes. The following inventory groups the endpoints by what a caller can do without a login
session. A public route in Rails does not establish public internet access.

| Entry points                               | Admission and scope observed                                                                                                                                                                                                                                        |
| ------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| All four surfaces                          | Health, liveness, readiness, startup and revision reads, including `GET /api/v0/health.json` and `GET /api/v0/revision.json`. `POST /csp-violation-report` accepts anonymous telemetry.                                                                             |
| Base APP, COM and ORG                      | Browser preference pages and `GET/PATCH /api/v0/preferences/{cookie,theme,web_push}` act on the requesting browser's preferences. The preference write pipeline validates browser authority and CSRF. Base also has public landing, robots, sitemap and PWA routes. |
| Base APP and ORG                           | JWKS publishes public verification keys. The sign-in entry, OIDC callback and logout receiver have distinct browser state or signed-token requirements. The email unsubscribe action uses a scoped token.                                                           |
| Business APIs, storage and other protocols | The inspected owner APIs validate server-side credentials and check the actor and resource. The route review found no custom RPC, GraphQL or Server Action entry. Action Cable and automatic Active Storage routes are disabled.                                    |

The route review did not identify an anonymous caller that can select arbitrary email or SMS
recipients, initiate payments or LLM requests, or submit expensive video or GIS jobs. Health
queries, queue-backed work, logging and storage quotas have different owners. Provider billing
limits and production queue, database and storage utilization were outside the review.

Sources include the [Base routes](../../config/routes/base.rb),
[Tech routes](../../config/routes/tech.rb),
[preference browser API](../../app/controllers/concerns/preference_browser_api.rb),
[owner API admission](../../app/controllers/concerns/avatar_authority_api_endpoint.rb#L34) and
[framework route settings](../../config/application.rb#L97).

## Audit record

- Revision `29d72ed24acd70722f83a2f06ef61db0a4225276`. Development ingress observations included the
  pre-existing working-tree changes to `compose.yaml` and
  `docs/operations/development-host-port-exposure.md`. Production boot was disabled at this
  revision.
- Two focused runs of existing Rails tests covered OIDC callbacks and protocol checks, back-channel
  logout, API bearer validation, identity resolution, unfinished registration, administrative lock
  behavior, authorization policies and request body limits. Together they completed 70 tests with
  452 assertions, zero failures, errors or skips. Brakeman reported zero warnings and zero scan
  errors. The tests did not exercise every finding.
- Ruby and JavaScript dependency audits reported the findings linked above. The review also resolved
  the development Vite configuration, inspected Swagger/OpenAPI middleware ordering and built
  production-mode frontend assets. Runtime request timing, size-based inference, real provider
  quotas, deployed credentials, logs, WAF, CDN and storage policies were not measured.
- The review used OWASP ASVS 5.0.0, tag `v5.0.0_release`, source commit
  `5cf9b032440be53ce345ab3c130fda46ba1ce7a2`.
  [ASVS release](https://github.com/OWASP/ASVS/releases/tag/v5.0.0_release).

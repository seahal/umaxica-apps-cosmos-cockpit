# Browser security headers, cookies and storage access at deployment

**Deployment checks.** This version raises during production boot until a database provider is
selected. Production settings reviewed below describe intended behavior. The audit did not inspect
live response headers, a CDN policy, object-store ACLs or production logs.
[Production boot guard](../../config/application.rb#L18).

| Control                   | Observation                                                                                                                                                                                                                                                                                                                     | Decision or evidence still needed                                                                                                                                                                                                |
| ------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| HTTPS and HSTS            | Rails assumes a TLS-terminating proxy, enables SSL and sets HSTS to one year with subdomains. Preload is off.                                                                                                                                                                                                                   | Verify that the origin admits only intended upstreams and that the edge actually serves the intended HTTPS and HSTS policy.                                                                                                      |
| Cookie scope and CSRF     | The Rails session uses a host-only cookie, `Secure` in production, `HttpOnly` and explicit `SameSite=Lax` for browser return flows. The general production SameSite default is Strict, and production forgery protection is enabled. Development secure-cookie behavior depends on configuration.                               | Check the effective cookie attributes on the TLS path for each surface. Preserve valid OIDC returns and the refusal of cross-origin mutations when assessing changes.                                                            |
| CSP, CORS and compression | CSP enforcement uses script nonces, restricts connections to the same origin and Turnstile in production, and disables objects. Images and fonts allow HTTPS and data sources, and styles allow HTTPS. The Rack CORS initializer contains a commented example. The production compression list excludes HTML and includes JSON. | Establish which external asset sources each surface needs. Inspect effective CORS and compression at the edge, including authenticated responses. The audit did not establish a cross-origin read or a compression side channel. |
| Static files and storage  | Production Rails static serving is disabled. Active Storage routes and the Action Cable mount are disabled. The S3 Terraform module enables all four public-access blocks.                                                                                                                                                      | Identify which environment applies that module, including any bucket policy, CDN exceptions or direct object access. Repository declarations alone cannot establish deployed reachability.                                       |

Sources include [production settings](../../config/environments/production.rb#L39),
[session cookie options](../../lib/jit_session_cookie_config.rb#L29),
[RP cookie options](../../app/services/oidc_rp_browser_credential_contract.rb),
[CSP](../../config/initializers/content_security_policy.rb#L66),
[CORS](../../config/initializers/cors.rb),
[compression](../../config/environments/production.rb#L195),
[framework routes](../../config/application.rb#L97) and
[bucket policy controls](../../terraform/modules/object_storage/main.tf#L25).

The application has a host allowlist with a narrow health-probe exemption. Decide who should see
readiness and revision information at the edge. Operator dashboards, build artifact publication and
anonymous probe workload each have their own follow-up.
[Health probe matching](../../lib/health_probe_paths.rb),
[anonymous endpoint limits](2026-11-18-anonymous-endpoint-resource-limits.md),
[source maps](2026-11-18-production-source-map-publication.md).

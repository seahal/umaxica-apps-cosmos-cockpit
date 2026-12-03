# Cloudflare Request Paths and Trust Boundaries

This document records how requests reach the Rails surfaces that remain after the surface hard
reset. Cloudflare Tunnel, Cloudflare Access, and Workers VPC are distinct trust domains.

## Rails host ownership

Rails host authorization admits the configured hosts for the locally served surfaces only:

- Base app, com, and org;
- Tech org;
- Mission, Flipper, Blazer, PgHero, Swagger, and Coverband tool hosts.

Development admits Base and Tech localhost aliases and the six dedicated operator-tool governance
hosts. No operator tool is routed on a `.core.dev.localhost` host. Unknown hosts reach the explicit
unknown-host responder.

The former Auth, Core, Warp, Palm, Edit, Docs, News, Help, Info, and Guid hosts are not local Rails
routes. Governance does not host the Visa provider or credential ceremonies. Base App uses its
configured Visa host family for RP requests and sends browser authorization and logout navigation
through Jump. Access and deployed Jump readiness remain external dependencies.

## Host versus routing target

A Tunnel ingress `service:` address and a Workers VPC Service address are routing targets. They do
not become the request's Rails `Host` merely because they receive the connection. Rails validates
the HTTP `Host` header and, when present, the last `X-Forwarded-Host` value. A proxy that sets those
headers must preserve the host family intended for the route.

Production browser requests use public surface hosts. Development requests may arrive through the
Access-protected tunnel or a private local ingress; host authorization admits only the configured
current surface hosts for those paths.

For HTTPS browser writes, the origin Rails reconstructs must match the browser `Origin` (scheme,
host, and port). Preserve the external origin at the proxy and configure `TRUSTED_PROXIES` for the
proxy's actual TCP peer address. Use an exact address when possible. For a host-native listener
reached by a proxy through IPv4 loopback, that address is `127.0.0.1/32`. Do not use a broad range
to make CSRF errors disappear. Restart Rails after changing its boot environment.

A same-origin browser request can still receive HTTP 422 when the proxy makes Rails reconstruct a
different origin. Check forwarding before changing CSRF configuration. For Base Experience writes,
also provision the three realm-specific Display Snapshot signing and verification key pairs in the
development environment. A missing signing key fails separately, after CSRF verification. Keep
development keys out of version control and separate from test and deployed keys.

## Trust boundaries

- Cloudflare Access authenticates the operator before the request reaches development tools or
  protected development surfaces.
- Rails still enforces its own route, session, authorization, CSRF, and CSP boundaries.
- Base App and Base Org RP entry, callback, local sign-out and Back-Channel Logout routes are
  host-constrained and use independent RP cells. External authorization and logout navigation use
  Jump. Tech RP protocol routes remain absent; local session validation, verification and withdrawal
  keep their own browser and authorization checks.
- Operator tools retain their own Basic Auth checks even when an upstream proxy also authenticates.

Do not treat a routing target, development alias, or external authority origin as proof that a
request belongs to another local surface. The controller owner and host constraint remain explicit.

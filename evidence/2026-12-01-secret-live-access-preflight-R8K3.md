# Local Access and Cockpit Secret browser preflight

Cockpit HEAD: `987bf8f96`. Access HEAD: `74fb23889`. The existing development worktrees were used
without restarting services or editing either environment.

- Direct loopback requests used the configured Host header and no public ingress. Cockpit on port
  3020 returned 401 for the unauthenticated Secret list. Access on port 3010 returned a real 200
  OIDC discovery response for the App Visa host. The document identifies the configured HTTPS App
  issuer, authorization endpoint, token endpoint and PAR endpoint. Discovery alone does not prove
  the authenticated round trip stays on the intended local services.
- A read-only PostgreSQL query confirmed the RP intent and Zenith receipt tables are present in the
  local development databases. No migration or data mutation was run.
- Browser discovery returned no controlled browsers and reported an unavailable browser host. No
  authenticated disposable development browser session was available for this check. No credentials,
  OTPs, or Secret values were collected. No operation result beyond the unauthenticated preflight is
  claimed.

Resume with a controllable browser signed in to a disposable development account with an allowed
Step-Up method. Confirm both process access logs show the local round trip. Exercise reservation,
one-time presentation, native storage confirmation, rename, revocation, and a repeat visit to the
presentation page without recording any plaintext.

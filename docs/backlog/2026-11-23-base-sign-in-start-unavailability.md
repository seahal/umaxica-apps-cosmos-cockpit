# Explain and diagnose temporary failures at Base sign-in start

Status: Open. Owner: Cockpit (Base App and Org).

## Observation

In the 2026-11-23 development logs, two Base App `POST /sign` requests redirected to
`/sign/interruption` after about 685 ms and 507 ms, before credential entry. Neither attempt
recorded a Visa response status. The next attempt recorded HTTP 201 for the pushed authorization
request (PAR) and redirected the browser to Visa. The logs do not establish Access overload or the
precise cause of either failure. Source inspection used Cockpit revision
`ee7adee90d120666a83dc8d20065fa5b27773aa0` with local changes.

The [Visa client](../../app/adapters/base_fapi_visa_client.rb) groups several different failures
under one exception. The
[login start operation](../../app/operations/base_fapi_login_start_operation.rb) can return an
interruption, and the [entry controller](../../app/controllers/concerns/base_fapi_sign_entry.rb)
directs the user to a generic interruption page.

## Proposed behavior

1. Carry a confirmed temporary dependency failure through login start to the page. For HTTP 503 or a
   transport failure, explain that the authentication service could not be reached or could not
   handle the request and ask the user to try signing in again later. For an unclassified start
   failure, say that sign-in could not start. Preserve the return and retry links. Retrying starts a
   fresh login through the existing entry. Render the feedback on the page.
2. Record a structured operational event for the failed start with the request correlation ID,
   realm, failed stage, elapsed time, and HTTP status when received or a bounded failure category
   when no response arrived. Keep upstream bodies, exception messages, URLs with query strings,
   tokens, credentials, and cookies out of the event. Follow the
   [observability boundary](../security/observability-boundary.md).

Verify in Base App and Org that an upstream 503 and a transport failure show the temporary failure
guidance, remain distinguishable in logs, and allow a fresh attempt. Verify that an unclassified
failure uses the generic start message and that successful PAR still redirects to Visa.

Scope covers failures Cockpit observes before handing off the browser. A failure served directly to
the browser by Access or its proxy belongs at that boundary.

## Observation 2026-11-25 (Access not running)

After a development environment reset, Cockpit was started before Access. Each Base App `POST /sign`
(`https://www.umaxica.app/sign?ri=jp`) answered HTTP 503 directly, without the redirect to
`/sign/interruption` seen on 2026-11-23, and the page showed only the generic
"時間をおいて再実行してください" message. The log recorded `oidc.base_fapi.visa_unavailable` with
`error_class` `Oidc::AcmeServiceOrigin::ConfigurationUnavailable` and no stage, elapsed time or
failure category. Starting Access fixed it. This gives a reliable reproduction of the
transport-failure case and shows at least two failure paths with different browser outcomes (direct
503 and interruption redirect).

## Additional proposals (2026-11-25, not yet decided)

- Cockpit: bound the time spent waiting on Access and cache Visa discovery and JWKS within their
  validity, so a brief Access stall does not fail sign-in start. Do not retry automatically in the
  browser or in the background; retrying stays a user action. Consider refusing quickly in Cockpit
  for a short period after consecutive failures (circuit breaker) to avoid adding load to a busy
  Access.
- Copy: make clear the failure is not caused by the user's input, keep internal names and exception
  classes out of the page, and give one retry action and one return link.
- Log categories: distinguish connection failure, upstream 503, timeout and configuration
  (discovery) failure, so "Access not running" is visible from the log alone.
- Access (needs an ADR, owned by Access): when overloaded, refuse early with 503 and `Retry-After`
  instead of slow timeouts; shed new authorization starts (PAR) before token refresh and in-progress
  ceremonies; never relax authentication or authorization checks under load (fail closed).

Suggested order: page copy and retry flow, log categories, timeouts and discovery caching, then the
Access load-shedding decision.

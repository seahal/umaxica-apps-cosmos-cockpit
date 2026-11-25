# Rate-limit store failures and client IP attribution

Deferred after the static review of Governance at `29d72ed24acd70722f83a2f06ef61db0a4225276` on
2026-11-18. Two independent conditions affect the strength of IP-based limits.

## Rate-limit store connection failure

Production uses a dedicated Valkey URL and namespace through `RedisCacheStore`. Its error handler
records the operation and exception class. In the installed Rails revision,
`RedisCacheStore#increment` uses `failsafe`, which returns `nil` on a Redis connection error.
`ActionController::RateLimiting#rate_limiting` rejects the request only when the increment returns a
count above the threshold. A connection outage therefore allows the request through this counting
step. Other authentication, database and admission checks still apply.
[Production store](../../config/environments/production.rb#L108) ·
[Error handler](../../lib/umaxica/valkey/store_error_handler.rb#L14) ·
[Rails dependency revision](../../Gemfile.lock#L32) ·
[Valkey separation decision](../../adr/solid-cache-removal-and-valkey-cache-separation.md)

This affects the default Base browser limits and the anonymous CSP report intake, among other
callers using that store. The repository alone cannot establish effective upstream quotas, their
scope or their behavior during an outage. The October login item documents earlier local credential
endpoints whose ownership has since changed.
[Base APP limit](../../app/controllers/base/app/application_controller.rb#L72) ·
[CSP limit](../../app/controllers/concerns/csp_violation_report.rb#L19) ·
[Earlier login rate-limit review](2026-10-22-login-rate-limit-guarantees.md)

## Client IP trust

The application installs `TrustedForwardedHeaders` ahead of Rails IP resolution. It strips a named
set of forwarding headers for a peer outside the configured trusted proxies. The list omits
`HTTP_CLIENT_IP`. In the pinned Action Pack, `ActionDispatch::Request#client_ip` reads that header,
and `RemoteIp::GetIp#calculate_ip` considers it ahead of the socket address. If an untrusted direct
peer can reach the origin, client-controlled input can therefore affect an IP-based partition and
the address recorded by authorization auditing. Whether a production edge permits that path or
strips the header was unverified. The existing middleware tests exercise other forwarding headers.
[Middleware installation](../../config/application.rb#L137) ·
[Stripped headers](../../lib/trusted_forwarded_headers.rb#L5) ·
[Authorization audit](../../app/controllers/concerns/authorization_audit.rb#L66) ·
[Existing middleware tests](../../test/middleware/trusted_forwarded_headers_test.rb#L7)

## Deferred decisions

Establish the required behavior during a counter outage for each sensitive operation, with the
availability cost of refusal and the independent upstream controls recorded. For IP attribution,
reconcile the edge's header replacement rules with every address source read by the locked Rails and
Rack versions. Evidence for closure would cover trusted and untrusted peers, final IP attribution
and an isolated store outage at a real controller boundary. The review used installed dependency
source and repository code. It did not exercise an outage or send network probes.

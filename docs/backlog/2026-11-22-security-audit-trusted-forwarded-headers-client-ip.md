# `TrustedForwardedHeaders` omits `HTTP_CLIENT_IP`, `HTTP_X_FORWARDED_SCHEME`, and `HTTP_X_FORWARDED_SSL`

Status: Trusted-header tests pass and `TrustedForwardedHeaders` is middleware index 0 in development and test (2026-11-24). Production stack verification is blocked because no production database provider is configured. The Rails suite was interrupted at 4,504 runs, 21,282 assertions, 34 failures, and 1,501 errors; repository-wide RuboCop and Brakeman also retain the findings recorded in the closeout evidence.
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-18-rate-limit-store-and-client-ip.md`](2026-11-18-rate-limit-store-and-client-ip.md).

## Affected locations

- `lib/trusted_forwarded_headers.rb:5-12`, `20-23`, `36-38`
- `config/application.rb:141-150`

## Observation

`TrustedForwardedHeaders` runs before `ActionDispatch::RemoteIp` and strips
`HTTP_FORWARDED`, `HTTP_X_FORWARDED_FOR`, `HTTP_X_FORWARDED_HOST`, `HTTP_X_FORWARDED_PORT`,
`HTTP_X_FORWARDED_PROTO`, and `HTTP_CF_CONNECTING_IP` when `REMOTE_ADDR` is not in
`trusted_proxies`. It does **not** strip `HTTP_CLIENT_IP`, `HTTP_X_FORWARDED_SCHEME`, or
`HTTP_X_FORWARDED_SSL`.

## Risk

`ActionDispatch::RemoteIp::GetIp#calculate_ip` reads `HTTP_CLIENT_IP` alongside
`HTTP_X_FORWARDED_FOR`. When an untrusted direct peer sends a `Client-Ip` header without
`X-Forwarded-For`, `request.remote_ip` resolves to the attacker-supplied IP, bypassing all
IP-keyed `rate_limit` controls (`by: -> { request.remote_ip }`) and spoofing client IPs in
security/audit logs. Leaving `HTTP_X_FORWARDED_SCHEME` and `HTTP_X_FORWARDED_SSL` similarly lets
untrusted peers spoof `request.ssl?` / `request.scheme`.

## Recommended remediation

Add `"HTTP_CLIENT_IP"`, `"HTTP_X_FORWARDED_SCHEME"`, and `"HTTP_X_FORWARDED_SSL"` to
`TrustedForwardedHeaders::FORWARDED_HEADER_KEYS` and cover them with middleware tests.

## 2026-11-23 implementation disposition

The three omitted headers are now stripped for untrusted peers. `TrustedForwardedHeaders` is
moved to the outermost middleware position after Railties finish adding middleware. The live
development stack confirmed it at index 0. Focused RuboCop passed; Rails tests are blocked before
execution by the missing PostgreSQL socket, and the production stack could not boot because its
database provider is not configured.

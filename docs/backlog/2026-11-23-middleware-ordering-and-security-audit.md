# Middleware Ordering and Security Audit (Cockpit)

Status: partial selected remediation implemented (2026-11-23); full middleware audit remains open.
Owner: Cockpit.
Baseline: `ee7adee90d120666a83dc8d20065fa5b27773aa0` plus working tree.
Standards: OWASP ASVS 5.0 (V3.4, V4.1, V5.2, V8.2).
Related: [`2026-11-22-security-audit-trusted-forwarded-headers-client-ip.md`](2026-11-22-security-audit-trusted-forwarded-headers-client-ip.md).

## Trigger

An audit of `umaxica-apps-cosmos-access` on 2026-11-23 found that `TrustedForwardedHeaders` was inserted behind `ActionDispatch::HostAuthorization`, `ActionDispatch::SSL`, and index-`0` response boundary middlewares, allowing untrusted peers' `X-Forwarded-*` headers to reach earlier middlewares unstripped. Additional defects were found in `RequestBodySizeLimit` (unnormalized `PATH_INFO`, uncovered endpoints) and response cache-control / availability middlewares.

## Initial Observation in Cockpit (`config/application.rb`)

- `config/application.rb:146-150`: `TrustedForwardedHeaders` is inserted before `ActionDispatch::RemoteIp`, which places it **after** `BaseSignResponseCacheControl` (inserted at index `0`, line 157), `ActionDispatch::HostAuthorization`, `ActionDispatch::AssumeSSL`, and `ActionDispatch::SSL`.
- `config/application.rb:153`: `RequestBodySizeLimit` is inserted after `ActionDispatch::RequestId`.
- `config/application.rb:155`: `CredentialDeletionFinalizer` is inserted before `ActionDispatch::ShowExceptions`.
- `config/application.rb:157`: `BaseSignResponseCacheControl` is inserted at index `0`.

## Audit Scope

Inspect the full middleware stack (`bin/rails middleware` in development, test, and production configurations) and every custom middleware under `lib/` and `config/initializers/`:

1. **Forwarded-header stripping order (`TrustedForwardedHeaders`)**:
   - Confirm whether untrusted direct peers can reach `BaseSignResponseCacheControl`, `ActionDispatch::HostAuthorization`, `ActionDispatch::AssumeSSL`, or `ActionDispatch::SSL` with unstripped `Forwarded`, `X-Forwarded-Host`, `X-Forwarded-Proto`, `X-Forwarded-For`, or `CF-Connecting-IP`.
   - Evaluate moving `TrustedForwardedHeaders` to index `0` (outermost, ahead of all other middlewares) and reconcile with `2026-11-22-security-audit-trusted-forwarded-headers-client-ip.md`.
2. **Pre-parser body size limits (`RequestBodySizeLimit`)**:
   - Verify whether `RequestBodySizeLimit` runs before `Rack::MethodOverride` and Rails parameter parsing, normalizes `PATH_INFO` (trailing/double slashes), and covers all sensitive JSON and form POST endpoints.
3. **Cache-control and response boundary middlewares (`BaseSignResponseCacheControl`, `CredentialDeletionFinalizer`, exception apps)**:
   - Check for uncovered personal/authentication/error paths missing `Cache-Control: private, no-store`, and check whether any middleware depends on unstripped `X-Forwarded-Host`.
4. **Availability / routing / mounted-engine middlewares**:
   - Verify health probes (`/health/*`) are not accidentally blocked by availability/gate middlewares, and check whether plain Rack engines bypass role/auth guards.
5. **Dead or leftover middlewares from the Cosmos split**:
   - Identify any middleware still registered in `config/application.rb` or initializers that no longer belongs to Cockpit.

## Expected Output

Record concrete findings (with exact file paths, line numbers, effective middleware order, and impact) in `evidence/` or update this entry before proposing fixes.

## 2026-11-23 selected implementation disposition

The selected forwarded-header work adds the omitted client-IP and scheme headers to the stripping
middleware and places it at effective middleware index 0. `direnv exec . bin/rails middleware`
confirmed this order in development after Rails and mounted middleware initialization. The
production stack could not boot because its database provider is not configured. Request-body
limits, other cache-control coverage, health probes, mounted-engine review, and dead middleware
inventory remain outside this selected remediation and have not been audited here.

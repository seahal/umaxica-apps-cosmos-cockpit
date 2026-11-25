# Unthrottled Jump return (`?rt=`) JWKS refetch, shared cache eviction, and pre-rate-limit execution

Status: Jump return ordering, JWKS refetch/cache protection, and issuer verification tests pass in the 219-run focused suite (2026-11-24). Repository-wide verification remains open: the Rails suite was interrupted at 4,504 runs, 21,282 assertions, 34 failures, and 1,501 errors, mostly foreign-key fixture errors outside this focused set; RuboCop reports 59 repository offenses and direct Brakeman reports four weak `Unscoped Find` warnings.
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-18-jump-jwks-refresh-limits.md`](2026-11-18-jump-jwks-refresh-limits.md).

## Affected locations

- `app/values/jump_rt_return_verifier.rb:57-61`, `114-147`, `161-189`
- `app/controllers/base/app/application_controller.rb:68-80`
- `app/controllers/base/org/application_controller.rb:69-81`

## Observation

1. In `Base::App::ApplicationController` (line 68) and `Base::Org::ApplicationController`
   (line 69), `before_action :verify_jump_return_rt!, if: :jump_return_rt_request?` executes
   **before** `rate_limit_with_required_counter`.
2. In `JumpRtReturnVerifier#public_key_for(kid)` (lines 114-125), negative caching is keyed per
   `kid`. For every unknown `kid`, line 118 calls `jwks_keys(force: true)` -> `cached_jwks(force: true)`,
   which runs `Rails.cache.delete(cache_key)` (line 132) and performs a synchronous HTTPS GET to
   `jwks_url` (1s open + 2s read timeout) with no per-issuer refetch cooldown and no prior `iss`
   check.

## Risk

An unauthenticated caller sending `GET /?rt=...` with random `kid` values bypasses the surface rate
limiter, continuously evicts the shared `jump_rt:return_jwks:*` cache entry for legitimate traffic,
and triggers one synchronous outbound HTTPS request per incoming request (worker thread exhaustion
and upstream JWKS amplification DoS).

## Recommended remediation

- Move `verify_jump_return_rt!` after `rate_limit_with_required_counter` in both Base application
  controllers (matching `Tech::Org::ApplicationController:49-59`).
- Gate `JumpRtReturnVerifier` JWKS refetches behind `OidcJwksRefetchLimiter` (or reuse
  `OidcOpJwksClient`), avoid deleting the existing valid cache entry before a replacement fetch
  succeeds, and verify `unverified_payload["iss"] == jump_origin` before refetching.

## 2026-11-23 implementation disposition

The verifier checks the unverified issuer before key lookup, limits refetches per issuer while
retaining the current valid JWKS on failed replacement, and Base App/Org return callbacks run after
the required request counter. Focused RuboCop passed. Focused Rails tests are blocked before
execution by the missing configured PostgreSQL socket.

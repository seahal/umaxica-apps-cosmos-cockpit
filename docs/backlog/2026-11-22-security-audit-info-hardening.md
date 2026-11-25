# Security audit Info / defense-in-depth hardening items (2026-11-22)

Status: open (Info / hardening recommendations from 2026-11-22 security audit).
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.

## 1. Enable `require_public_address: true` on non-local external outbound HTTP callers

- **Locations**: `app/lib/outbound_http/connection.rb:28-47`,
  `app/lib/outbound_http/connection_adapter_port.rb:13-69`
- **Detail**: `OutboundHttp::ConnectionAdapterPort` implements IP pinning and private-range
  blocking, but `require_public_address` defaults to `false` and is not enabled by any caller.
  Enable `require_public_address: true` outside local environments for external endpoints (such as
  `JitSecurityTurnstileVerifier` and `JumpRtReturnVerifier`).

## 2. Correct JWT decode option name in `SecurityJwtJumpRtTokenCodec`

- **Location**: `app/values/security_jwt_jump_rt_token_codec.rb:73`
- **Detail**: Passes `verify_exp: true` instead of `ruby-jwt`'s `verify_expiration: true`
  (expiration is still checked by default, so there is no active bypass).

## 3. Quote table identifier in private backfill helper

- **Location**: `app/operations/staff_identity_audit_event_bigint_backfill_operation.rb:194-207`
- **Detail**: Interpolates `#{table}` directly into `LOCK TABLE` / `FROM` in a private method
  called only with `:staff_identity_audit_events`. Use `connection.quote_table_name(table)`.

## 4. Replace `to_unsafe_h` in preference endpoints

- **Locations**: `app/controllers/concerns/preference_web_cookie_endpoint.rb:99`,
  `app/controllers/concerns/preference_web_theme_endpoint.rb:58`
- **Detail**: Not exploitable for mass assignment (immediately sliced/normalized), but bypasses
  Strong Parameters instrumentation.

## 5. Resolve Brakeman Weak `Unscoped Find` warning blocking `exit_on_warn`

- **Location**: `app/queries/client_secret_identity_resolver_query.rb:21`
- **Detail**: Brakeman reports `Unscoped Find` (Weak) on `Client.find_by(id: owners.first)`,
  exiting with code `3` under `config/brakeman.yml`. Verified false positive for IDOR (derived
  from verified blind-index contacts with `owners.one?`), but refactoring the lookup avoids CI
  gate failures without introducing Brakeman ignores.

## 6. Replace development key fallback before production H3 envelope deployment

- **Locations**: `app/values/base_app_h3_envelope.rb:20`,
  `app/values/base_app_h3_development_keys.rb:22-24`
- **Detail**: `BaseAppH3Envelope.decrypt` defaults `recipient_key:` to
  `BaseAppH3DevelopmentKeys.recipient_private_key`, which safely fails closed (`Unavailable`)
  outside `Rails.env.development?`, and will require a production key provider before rollout.

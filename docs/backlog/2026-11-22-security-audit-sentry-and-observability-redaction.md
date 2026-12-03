# Sentry `before_send` redaction gaps and `ObservabilityRedactor` hyphen normalization bug

Status: Redactor and Sentry `before_send` tests pass in the 219-run focused suite (2026-11-24). Repository-wide verification remains open: the Rails suite was interrupted at 4,504 runs, 21,282 assertions, 34 failures, and 1,501 errors, mostly foreign-key fixture errors outside this focused set; RuboCop reports 59 repository offenses and direct Brakeman reports four weak `Unscoped Find` warnings.
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-18-development-ingress-and-diagnostics.md`](2026-11-18-development-ingress-and-diagnostics.md).

## Affected locations

- `config/initializers/sentry.rb:8-26`
- `lib/observability_redactor.rb:9-26`, `68-74`
- `config/initializers/filter_parameter_logging.rb:4-60`

## Observation

1. **`ObservabilityRedactor` hyphen normalization bug**: `SENSITIVE_HEADER_KEYS` contains
   hyphenated entries (`"set-cookie"`, `"x-csrf-token"`, `"x-request-id"`, `"x-forwarded-for"`,
   `"dpop-proof"`), while `sensitive_key?` normalizes keys with `key.to_s.tr("-", "_").downcase`
   (line 69). As a result, `"X-Forwarded-For"`, `"X-Request-Id"`, `"HTTP_X_FORWARDED_FOR"`,
   `"HTTP_CF_CONNECTING_IP"`, and `"REMOTE_ADDR"` never match `SENSITIVE_HEADER_KEYS` or
   `SENSITIVE_KEY_PATTERN`.
2. **Missing sensitive key patterns**: Compared to `filter_parameter_logging.rb`,
   `ObservabilityRedactor::SENSITIVE_KEY_PATTERN` omits `telephone`, `birthdate`, `ssn`, `cvv`,
   `cvc`, `pem`, `certificate`, `jwk`, `jwks`, `keyset`, `recovery_code`, `h3_envelope`,
   `h3_reference`, `credential`, `credential_id`, `logout_intent_proof`, `salt`, and `crypt`.
3. **Sentry `before_send` omissions**: `config/initializers/sentry.rb:8-26` scrubs
   `event.request.*`, `extra`, `tags`, `user`, and `breadcrumbs`, but does not scrub
   `event.exception&.values` (exception messages and frame vars), `event.message` /
   `event.logentry`, `event.contexts`, or `event.transaction`.

## Recommended remediation

- Normalize `SENSITIVE_HEADER_KEYS` to underscore form (including Rack-prefixed IP headers) and
  align `SENSITIVE_KEY_PATTERN` with `filter_parameter_logging.rb`.
- Scrub `event.exception&.values`, `event.message`, `event.logentry`, `event.contexts`, and
  `event.transaction` in `config/initializers/sentry.rb`.
- Add unit tests verifying redaction of `X-Forwarded-For`, `HTTP_X_FORWARDED_FOR`, `telephone`,
  `jwk`, `recovery_code`, and exception messages.

## 2026-11-23 implementation disposition

`ObservabilityRedactor` now normalizes hyphenated and Rack-prefixed header names and includes the
selected sensitive-key families. Sentry scrubs request, exception, message, transaction, context,
tag, extra, user and breadcrumb values; log events use their own callback. Focused RuboCop and
direct redactor/Sentry checks passed. Rails Minitest execution is blocked before tests run by the
missing configured PostgreSQL socket.

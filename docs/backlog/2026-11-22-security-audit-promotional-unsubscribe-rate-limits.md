# Unauthenticated promotional email unsubscribe endpoints lack `rate_limit`

Status: open (Medium finding from 2026-11-22 security audit).
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-18-anonymous-endpoint-resource-limits.md`](2026-11-18-anonymous-endpoint-resource-limits.md).

## Affected locations

- `app/controllers/base/app/preference/emails_controller.rb:9-20`
- `app/controllers/base/org/preference/emails_controller.rb:9-20`
- `app/controllers/concerns/promotional_email_unsubscribe_actions.rb:17-56`
- `app/controllers/base/app/bare_controller.rb:8-22`
- `app/controllers/base/org/bare_controller.rb:8-22`

## Observation

Both `EmailsController` classes use `AUTHENTICATION_MODE = :bare` and inherit from
`BareController`, which includes `::RateLimit` as a helper without declaring a `rate_limit`.
Neither controller nor `PromotionalEmailUnsubscribeActions` declares a `rate_limit`, so
unauthenticated `GET`, `POST` (RFC 8058 one-click unsubscribe without Turnstile), and `DELETE`
requests perform DB lookups (`ClientEmail.find_by` / `OperatorEmail.find_by`) and HMAC/token
verification per request without throttling.

## Recommended remediation

Add an explicit IP-based `rate_limit` declaration to `PromotionalEmailUnsubscribeActions` (or both
`EmailsController` classes).

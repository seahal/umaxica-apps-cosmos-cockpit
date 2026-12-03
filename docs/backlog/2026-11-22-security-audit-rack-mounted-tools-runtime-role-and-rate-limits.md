# Mounted Rack admin tools (`Flipper::UI`, `Coverband`) bypass `RuntimeRoleRouteGuard` and lack rate limits

Status: open (Medium finding from 2026-11-22 security audit).
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-18-development-ingress-and-diagnostics.md`](2026-11-18-development-ingress-and-diagnostics.md).

## Affected locations

- `config/routes/flipper.rb:6-29`
- `config/routes/coverband.rb:8-37`
- `config/routes/mission.rb:6-17`
- `config/initializers/runtime_role_route_guard.rb:7-8`
- `lib/runtime_role_route_guard.rb:12-20`
- `lib/runtime_role.rb:104`, `108-116`, `136-146`

## Observation

`RuntimeRoleRouteGuard` is prepended only to `ActionController::Base` and `ActionController::API`.
Because `Flipper::UI.app(Flipper)` and `Coverband::Reporters::Web.new` are plain Rack apps mounted
in the router, `RuntimeRoleRouteGuard#process_action` never runs for them. Consequently,
`flipper-governance.umaxica.dev` is served by every process role (including `rp-base-app-ww`,
`rp-base-org-ww`, `domain-avatar`, and `domain-org`), even when `UMAXICA_RP_BROWSER_ADMISSION=closed`.
Neither `Flipper::UI` nor `MissionControl::Jobs` applies `FqdnAvailabilityGate` or a `rate_limit`
to their HTTP Basic Auth endpoints.

## Recommended remediation

Wrap mounted Rack admin apps with a Rack-level `RuntimeRole` guard and rate limiter, and restrict
`Flipper::UI` / `MissionControl::Jobs` to an explicit operator/admin runtime role rather than RP or
domain cells.

# 26 `ActionController::API` domain/owner API controllers bypass `FqdnAvailabilityGate`, and 25 lack `rate_limit`

Status: FQDN rejection, 119/120/121 rate-limit boundaries, and callback registration for all 26 owner APIs plus Tech capability API pass (2026-11-24). Repository-wide verification remains open: the Rails suite was interrupted at 4,504 runs, 21,282 assertions, 34 failures, and 1,501 errors, mostly foreign-key fixture errors outside this focused set; RuboCop reports 59 repository offenses and direct Brakeman reports four weak `Unscoped Find` warnings.
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-18-anonymous-endpoint-resource-limits.md`](2026-11-18-anonymous-endpoint-resource-limits.md).

## Affected locations

- `app/controllers/concerns/avatar_authority_api_endpoint.rb:12-142`
- `app/controllers/base/app/api/v0/avatar/*.rb` (8 controllers)
- `app/controllers/base/app/api/v0/identity/{selections,standings}_controller.rb` (2 controllers)
- `app/controllers/base/app/api/v0/membership/directory_controller.rb`
- `app/controllers/base/org/api/v0/avatar/*.rb` (5 controllers)
- `app/controllers/base/org/api/v0/iam/grants_controller.rb`
- `app/controllers/base/org/api/v0/identity/{selections,standings}_controller.rb` (2 controllers)
- `app/controllers/base/org/api/v0/membership/directory_controller.rb`
- `app/controllers/base/org/api/v0/support/{accounts,areas,enforcement_cases}_controller.rb` and
  `app/controllers/base/org/api/v0/support/enforcement_cases/{appeal_reviews,approvals,releases}_controller.rb` (6 controllers)
- `app/controllers/base/org/api/v0/tech_capability_checks_controller.rb:10-25` (has `rate_limit`,
  still omits `FqdnAvailabilityGate`)

## Observation

All 26 controllers inherit directly from `ActionController::API`. Unlike
`Base::{App,Org}::Oidc::ClosuresController`, none of them include `::FqdnAvailabilityGate` or
register `prepend_before_action :enforce_fqdn_availability!`. In addition, 25 of the 26 (all
except `TechCapabilityChecksController`) declare no `rate_limit`.

## Risk

1. **Surface kill-switch bypass**: Disabling `fqdn_available_base_service` or
   `fqdn_available_base_staff` stops browser routes, while all 26 `/api/v0/*` endpoints remain
   reachable and continue processing mutations (IAM grants, enforcement cases, avatar transfers).
2. **Unthrottled auth and writer DB load**: Unbounded requests to those 25 endpoints repeatedly
   trigger `BaseApiAuthorityTokenVerifier.call` (JWT decode, keyring verification, and writer DB
   lookups).

## Recommended remediation

Include `::FqdnAvailabilityGate` (with `ensure_fqdn_gate_first!`) and `::RateLimit` (with an
explicit `rate_limit` declaration) in `AvatarAuthorityApiEndpoint` or a shared API base controller,
and include `::FqdnAvailabilityGate` in `TechCapabilityChecksController`.

## 2026-11-23 implementation disposition

All 26 inventoried API controllers now observe the surface FQDN gate. The 25 controllers that
previously lacked an explicit limit now receive a per-IP 120-per-minute limit through the shared
Avatar endpoint; `TechCapabilityChecksController` keeps its existing limit and now observes the
gate. Focused RuboCop and the static inventory check passed. Rails behavior tests are blocked
before execution by the missing configured PostgreSQL socket.

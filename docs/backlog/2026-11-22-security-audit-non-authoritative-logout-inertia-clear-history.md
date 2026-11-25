# Non-authoritative sign-out sets `session[:inertia_clear_history]` on a 200 ERB response (wiped by middleware)

Status: open (Medium finding from 2026-11-22 security audit).
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-22-security-audit-visa-logout-inertia-history-cleanup.md`](2026-11-22-security-audit-visa-logout-inertia-history-cleanup.md).

## Affected locations

- `app/controllers/concerns/oidc_rp_logout_launcher.rb:114-116`
- `app/controllers/concerns/base_sign_out_destination.rb:13-27`

## Observation

`oidc_rp_logout_launcher.rb:115-116` sets `session[:inertia_clear_history] = true` and immediately
calls `render_oidc_rp_logout_completion`, which renders the non-Inertia ERB template
`shared/rp_sign_outs/show` with HTTP `200 OK`. `InertiaRails::Middleware#response` deletes
`session[:inertia_clear_history]` on every non-redirect response (`301/302/303/307/308` only), so
the flag is discarded before any Inertia response ever sees it. This path therefore relies solely
on `Clear-Site-Data: "cache", "storage"`.

## Recommended remediation

Either redirect (`303 See Other`) to an Inertia-rendered page so `session[:inertia_clear_history]`
survives to emit top-level `clearHistory: true`, or complete the migration away from Inertia on
authenticated surfaces.

# Visa-authoritative RP sign-out strips `Clear-Site-Data` and leaves encrypted Inertia history decryptable

Status: Visa-authoritative logout integration tests pass (6 runs, 131 assertions), covering cookie clearing and a newer-session 409 conflict (2026-11-24). Live Visa/Access and real-browser behavior remain unverified. The Rails suite was interrupted at 4,504 runs, 21,282 assertions, 34 failures, and 1,501 errors; repository-wide RuboCop and Brakeman retain the findings recorded in the closeout evidence.
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-21-base-inertia-render-inventory.md`](2026-11-21-base-inertia-render-inventory.md).

## Affected locations

- `app/controllers/concerns/oidc_rp_logout_launcher.rb:61-62`, `104-108`, `124-131`, `163-179`, `217-220`
- `app/controllers/concerns/base_sign_out_destination.rb:13-27`, `45-50`

## Observation

On Visa-authoritative logout return (`GET /sign_out`), `complete_oidc_rp_logout!` sets
`request.session_options[:skip] = true` (line 106). When Visa confirms `result.outcome == "stopped"`,
`complete_visa_authoritative_logout!` revokes the server-side RP session and calls
`render_browser_safe_logout_completion` (lines 217-220), which explicitly deletes the
`Clear-Site-Data` header (`response.delete_header("Clear-Site-Data")`). It also skips
`clear_oidc_rp_logout_credentials!`, `reset_session`, and `session[:inertia_clear_history] = true`.

## Context and risk

Omitting `Set-Cookie` and `Clear-Site-Data` on stale logout returns is an intentional protection
against overwriting a newer login established in another tab. However, while authenticated Base
screens remain rendered via Inertia with `config.encrypt_history = true`, keeping the
`sessionStorage` encryption key intact means a user on a shared browser can press Back after
confirmed sign-out and decrypt previously visited authenticated Inertia pages (identity PII,
standings, and admin views).

## Recommended remediation

- Long-term (root fix): Migrate remaining authenticated Inertia screens to server-rendered ERB
  with `Cache-Control: no-store` so signed-in page props are never stored in browser history.
- Interim: Evaluate safely clearing Inertia history (`clearHistory: true` / sessionStorage key
  eviction) and revoked local cookies when no newer login session is active in the browser.

## 2026-11-23 implementation disposition

After confirmed Visa stop, the RP removes local session cookies and sends
`Clear-Site-Data: "cache", "storage"` when no newer RP session exists. A newer session receives
the stale-completion response without cookie or storage deletion. Base App and Org sign-out
coverage was added, including the standalone completion page. Focused RuboCop passed; Rails tests
are blocked before execution by the missing configured PostgreSQL socket.

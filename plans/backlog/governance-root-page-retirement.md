# Governance root page (homepage) retirement

## Status

Proposed on 2026-11-21. Deferred: implementation is not yet authorized. Recorded at the user's
request as a backlog proposal.

## Proposal

Retire the root page (homepage) of cosmos governance, the same way as access. `/` would no longer
render its own content. It would only redirect to the main entry point (sign-in or dashboard).

## Rationale

governance is an administration surface. Its users arrive with a specific task, so a homepage adds
little value. When IDOR and similar authorization flaws are considered, every page that a
management surface carries is one more thing to reason about. It needs its own authorization
check, its own exposed data and its own tests. We prefer to shrink the attack surface rather than
add homepages to administration screens and grow the set of things to consider.

## Current findings (not exhaustive)

- `config/routes.rb:21`: `get "/", to: "unknown_hosts#show"` with the comment
  `FIXIME: I want to remove this, or use root!`
- `config/routes/base.rb:12`, `:227` and `:298`: `root "roots#index"`. `RootsController` also
  serves `resource :dashboard` (`base.rb:36`, `:315`).
- `config/routes/tech.rb:12`: `root to: "roots#index"`

## Follow-up when selected

- Decide what `/` does for each host: a redirect target, or 404. Match the access behavior,
  including the status code.
- Separate the dashboard from `RootsController` before removing the `roots#index` actions.
- Confirm that health checks, Cloudflare Tunnel and external monitors do not depend on `/`.
- Replace `root_path` / `root_url` references in views (logo, breadcrumbs, "back to top" links,
  post-sign-out and error pages) and in controllers.
- Replace root-page tests with redirect behavior tests.

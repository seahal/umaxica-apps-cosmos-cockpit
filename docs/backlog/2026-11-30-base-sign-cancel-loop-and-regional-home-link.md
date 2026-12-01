# Base Sign Cancel Loop and Regional Home Navigation (2026-11-30)

## Status

Pending owner decision. Recorded on 2026-11-30; implementation is not yet authorized.

## Context and observed behavior

- `GET /sign?ri=jp&target_link_uri=%2Fdashboard` on `www.umaxica.app` renders
  `app/views/shared/oidc_rp_sign_entries/show.html.erb` inside `layouts/standalone_ceremony` with a
  primary form submit (`POST /sign`) and a secondary Cancel link (`neutral_sign_cancel_path`).
- `OidcRpSignEntry#neutral_sign_cancel_path` and
  `OidcRpSignInterruption#interruption_cancellation_path` resolve to
  `target_link_uri || rp_cancellation_path(...)`.
- Because `target_link_uri` is typically a private page that triggered sign-in (such as
  `/dashboard`), clicking Cancel sends an unauthenticated browser back to `/dashboard`, where
  `BaseRpSignInRedirect#render_browser_rp_unauthenticated!` redirects it right back to
  `/sign?ri=jp&target_link_uri=%2Fdashboard`. The user is stuck in a loop with no exit.
- When `target_link_uri` is absent, Cancel lands on `/sign/cancellation`, which renders a plain-text
  body (`text/plain`) with no further navigation.
- Base (`www.umaxica.app`, `www.umaxica.org`, `www.umaxica.com`) intentionally does not serve a
  Rails homepage at `/` in order to reduce the application's attack surface (see
  `plans/backlog/governance-root-page-retirement.md` and
  `plans/backlog/2026-11-27-cloudfront-static-homepage.md`).

## Constraints and owner direction

- Keep Base free of a Rails-served homepage (`/`).
- Eliminate the Cancel redirect loop when `target_link_uri` points to an authenticated page.
- Prefer navigating to the regional public home derived from `ri` (for example
  `https://jp.umaxica.app/`) without adding an open redirect or a new Rails homepage route.

## Existing building block

- `app/values/regional_root_url_registry.rb` (`RegionalRootUrlRegistry.url_for(surface:, region:)`)
  already defines a literal allowlist mapping surfaces (`:app`, `:com`, `:org`) and regions
  (`RequestContextContract::ALLOWED_REGIONS`) to canonical regional root URLs (such as
  `https://jp.umaxica.app/` and `https://us.umaxica.app/`), returning `nil` for missing or
  unrecognized regions. It currently has no production callers.

## Options to decide between

### Option 1: Point the secondary action to the regional home (fallback to `/sign/cancellation`)

- Treat `target_link_uri` strictly as the post-login return target (`POST /sign` hidden field and
  OIDC state), never as the unauthenticated Cancel destination.
- Resolve the secondary link on `/sign` and `/sign/interruption` to
  `RegionalRootUrlRegistry.url_for(surface:, region:) || rp_cancellation_path(...)`.
- Use `rel="noopener noreferrer"` on cross-origin links so `target_link_uri` is not leaked via
  `Referer`.
- Decide whether the label stays "Cancel" or switches to "Home" when a regional URL is present.
- Preserves the `docs/design.md` standalone ceremony card rule (at most one primary and one
  secondary action) and adds no new routes or controllers on Base.

### Option 2: Separate Cancel (`/sign/cancellation`) from a regional Home link

- Point the card's secondary Cancel action to `/sign/cancellation` unconditionally (breaking the
  `/dashboard` loop).
- Add a separate regional Home link in the `standalone_ceremony` header or footer (and optionally on
  `/sign/cancellation` if converted to HTML) whenever `RegionalRootUrlRegistry.url_for(...)` returns
  a URL.

## Affected files and contracts when decided

- `app/controllers/concerns/oidc_rp_sign_entry.rb`
- `app/controllers/concerns/oidc_rp_sign_interruption.rb`
- `app/views/shared/oidc_rp_sign_entries/show.html.erb`
- `app/views/shared/oidc_rp_sign_interruptions/show.html.erb`
- `app/views/layouts/standalone_ceremony.html.erb` (if Option 2 is chosen)
- `docs/design.md` (standalone ceremony secondary return-link contract)
- `test/controllers/base/app/sign/standalone_ceremony_pages_test.rb`

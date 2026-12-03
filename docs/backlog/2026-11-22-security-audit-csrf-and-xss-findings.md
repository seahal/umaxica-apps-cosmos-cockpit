# CSRF and XSS security audit findings

Status: open (read-only static audit recorded on 2026-11-22). No implementation change is authorized
by this entry.
Baseline: `ee7adee90d120666a83dc8d20065fa5b27773aa0` plus working tree.
Companion entries exist in Access, Press and Sphere; each repository owns its own findings and
follow-up decisions.

## Summary

| Severity | CSRF | XSS | Total |
| :--- | :---: | :---: | :---: |
| High | 0 | 0 | 0 |
| Medium | 0 | 0 | 0 |
| Low (defense-in-depth) | 0 | 1 | 1 |
| Informational | 3 | 1 | 4 |

No exploitable High or Medium CSRF or XSS vulnerabilities were identified. Remaining items are
defense-in-depth hardening and parity checks.

## Findings

### [Low / Defense-in-Depth] XSS-1: CSP `style-src` and `style-src-elem` allow arbitrary `:https` origins (Remediated 2026-11-22)

- **Resolution (2026-11-22)**: Updated `config/initializers/content_security_policy.rb` to remove
  bare `:https` from `style_src` and `style_src_elem`, admitting `:self` plus the explicit
  `config.asset_host` origin when configured (alongside existing per-request nonces).

- **Location**: `config/initializers/content_security_policy.rb:95, 102, 118`
- **Observed behavior**: `policy.style_src(:self, :https)` and `policy.style_src_elem(:self, :https)`
  are configured alongside per-request nonces (`content_security_policy_nonce_directives`). Unlike
  `script-src` with `'strict-dynamic'`, CSP Level 3 does not ignore host/scheme allowlists in
  `style-src` / `style-src-elem` when a nonce is present.
- **Impact**: Defense-in-depth gap only (no HTML injection sink was found). If an HTML injection bug
  were introduced later, external stylesheets could be loaded from any HTTPS origin to exfiltrate
  DOM attribute values via CSS selectors.
- **Proposed remediation**: Replace bare `:https` in `style_src` and `style_src_elem` with explicit
  trusted origins (`:self` plus configured `PUBLIC_ASSET_URL` / `ASSET_URL` origin if needed).

### [Informational] CSRF-1: `Tech::Org::ApplicationController` omits `prepend: true` on `protect_from_forgery` (Remediated 2026-11-22)

- **Resolution (2026-11-22)**: Added `prepend: true` to `protect_from_forgery` in
  `app/controllers/tech/org/application_controller.rb` for parity with `Base::*` surface roots.

- **Location**: `app/controllers/tech/org/application_controller.rb:38-39`
- **Observed behavior**: `Base::App::ApplicationController:104`,
  `Base::Org::ApplicationController:104` and `Base::Com::ApplicationController:73` pass
  `prepend: true` to `protect_from_forgery`, while `Tech::Org::ApplicationController` omits it.
- **Why not exploitable today**: `guard_browser_rp_unsafe_request!` and
  `require_authenticity_token_for_unsafe_request!` are both prepended, and `config/routes/tech.rb`
  currently defines no state-changing routes on `Tech::Org::ApplicationController`.
- **Proposed remediation**: Add `prepend: true` to `protect_from_forgery` on
  `Tech::Org::ApplicationController` for parity before adding any unsafe Tech routes.

### [Informational] CSRF-2: `BrowserRpUnsafeRequestGuard` permits `Sec-Fetch-Site: same-site`

- **Location**: `app/controllers/concerns/browser_rp_unsafe_request_guard.rb:35-40`
- **Observed behavior**: `browser_rp_fetch_metadata_allowed?` allows `%w(same-origin same-site)`.
- **Why not exploitable today**: `browser_rp_origin_allowed?` (`request.base_url` exact match with
  empty `browser_rp_trusted_origins`), `forgery_protection_origin_check = true`, Rails `:header_or_legacy_token`
  and `require_authenticity_token_for_unsafe_request!` independently block sibling-subdomain CSRF.
- **Proposed remediation**: Tighten `browser_rp_fetch_metadata_allowed?` to `same-origin` only to
  match Rails 8.2 Fetch Metadata policy.

### [Informational] CSRF-3: Mounted `Flipper::UI` relies on its own CSRF layer behind HTTP Basic Auth

- **Location**: `config/routes/flipper.rb:6-28`
- **Observation**: `Flipper::UI` is a standalone Rack app behind fail-closed `Rack::Auth::Basic` and
  Cloudflare Access on `flipper-governance.umaxica.dev`, relying on `Flipper::UI`'s built-in
  authenticity token protection and the `SameSite=Lax` session cookie. Keep `Flipper::UI`'s CSRF
  protection enabled. (`Blazer`, `PgHero`, `Rswag`, `Coverband` are development-only.)

### [Informational] XSS-2: Mailer templates use `simple_format(@body)`

- **Locations**: `app/views/email/{app,com,org}/{alert_mailer,promotional_mailer}/notice.html.erb:3`
  (6 files)
- **Observation**: Uses Rails' default `simple_format` (`sanitize: true` via
  `Rails::HTML5::SafeListSanitizer`). Safe under current sanitizer rules; if plain text only is
  needed, consider explicit HTML escaping with paragraph/line-break formatting to avoid relying on
  an HTML sanitizer.

## Verified safe baseline controls

- Repository-wide `git grep` confirmed **zero** occurrences of `.html_safe`, `raw(`, `<%==`,
  `render html:`, `render inline:`, `ERB.new`, `javascript_tag`, inline `<script>` tags,
  `dangerouslySetInnerHTML`, `innerHTML`, `outerHTML`, `insertAdjacentHTML`, `document.write`,
  `eval(`, `new Function`, or `javascript:` across `app/`, `lib/` and `src/`.
- All surface roots (`ApplicationController`, `Base::{App,Org,Com}::ApplicationController`,
  `Tech::Org::ApplicationController`, and all `BareController`s) enforce `protect_from_forgery
  using: :header_or_legacy_token, with: :exception`; `Base::*` and `Tech::Org` additionally prepend
  `require_authenticity_token_for_unsafe_request!`; `forgery_protection_origin_check = true`;
  production pins `allow_forgery_protection = true` and excludes `text/html` from `Rack::Deflater`;
  CORS is disabled.
- `skip_forgery_protection` appears only in `CspViolationReport` (bounded, rate-limited,
  unauthenticated telemetry) and retired `410 Gone`
  `Base::App::Registration::EmailCredentialsController`.
- `ActionController::API` endpoints (`Oidc::ClosuresController`, `api/v0/{avatar,iam}/**`)
  authenticate via signed JWTs / `Authorization: Bearer` tokens, not browser cookies; browser
  preference APIs inherit `Base::*::ApplicationController` with full CSRF protection.
- OIDC login (`BaseFapiCallback`), logout (`OidcRpLogoutLauncher`), step-up callback and
  registration handoffs bind `GET` callbacks to browser-bound state/nonce/cookies and enforce
  `POST` + CSRF for logout initiation.
- Inline `send_data` avatar image endpoints enforce `AvatarImageUploader::ALLOWED_MIME_TYPES`
  (`image/jpeg`, `image/png`, `image/webp`, `image/gif`; no SVG/HTML).

## Coverage limits

- Read-only static code inspection only; `bin/rails test`, `bin/brakeman` and live browser checks
  were not executed.
- Mounted third-party engines (`Flipper::UI`, `MissionControl::Jobs`, and dev-only tools) were
  audited at their mount/auth boundaries, not inside gem internals.

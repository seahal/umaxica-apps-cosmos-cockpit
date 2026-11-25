# Security audit Low-severity findings (2026-11-22)

Status: open (Low findings from 2026-11-22 security audit).
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-18-authorization-response-differences.md`](2026-11-18-authorization-response-differences.md),
[`2026-11-18-input-and-output-boundaries.md`](2026-11-18-input-and-output-boundaries.md).

## 1. Pre-authorization record lookups create existence oracles (`404` vs `403` / `allowed: false`)

- **Locations**:
  - `app/controllers/base/app/api/v0/membership/directory_controller.rb:63-104`, `121`
  - `app/controllers/base/app/api/v0/avatar/groups_controller.rb:33`, `94-96`
  - `app/controllers/base/app/api/v0/avatar/group_avatar_memberships_controller.rb:33-34`, `84-92`
  - `app/controllers/base/org/support/clients_controller.rb:58-60`
  - `app/controllers/base/org/iam/grants_controller.rb:76-79`
- **Detail**: `find_by!` / `find` runs before `authorize!` / `allowed_to?`, letting callers without
  tenant membership or operator capability distinguish valid vs. non-existent public IDs.
- **Remediation**: Authorize collection/capability access before lookup on operator endpoints, and
  scope multi-tenant lookups via `authorized_scope` (returning `404` for unauthorized records).

## 2. `TechCapabilityChecksController#render_access_unavailable` calls undefined `render_problem`

- **Location**: `app/controllers/base/org/api/v0/tech_capability_checks_controller.rb:10-18`, `38-41`
- **Detail**: Omits `include ::ProblemDetailsRendering`, so `AccessOpDataUnavailableError` raises
  `NoMethodError` (HTTP 500) instead of returning HTTP 503.
- **Remediation**: Add `include ::ProblemDetailsRendering`.

## 3. Permissive Fetch Metadata (`same-site`) and blank `Origin` allowance in `BrowserRpUnsafeRequestGuard`

- **Location**: `app/controllers/concerns/browser_rp_unsafe_request_guard.rb:18-49`
- **Detail**: Permits `Sec-Fetch-Site: same-site` and blank `Origin` even when
  `browser_rp_trusted_origins` is empty, weakening cross-subdomain defense in depth alongside CSRF
  tokens.
- **Remediation**: Restrict `browser_rp_fetch_metadata_allowed?` to `same-origin` unless
  `browser_rp_trusted_origins` is non-empty (requiring a matching `Origin` for `same-site`).

## 4. Unbounded in-memory response buffering before size check in `OidcOpJwksClient`

- **Location**: `app/adapters/oidc_op_jwks_client.rb:238-242`
- **Detail**: Checks `MAXIMUM_RESPONSE_BYTES` (64 KiB) only after buffering the entire response
  body, unlike `OidcOpDiscoveryClient` and `JumpRtReturnVerifier`.
- **Remediation**: Enforce `MAXIMUM_RESPONSE_BYTES` incrementally via `request.options.on_data`.

## 5. Prefix allowlist without trailing slash in `OrgSecondPasskeyGate`

- **Location**: `app/controllers/concerns/org_second_passkey_gate.rb:10-12`, `26-28`
- **Detail**: `controller_path.start_with?(prefix)` without a trailing `"/"` would allow future
  sibling controllers sharing the prefix (e.g. `base/org/verifications_audit`) to bypass the gate.
- **Remediation**: Change to `controller_path == prefix || controller_path.start_with?("#{prefix}/")`.

## 6. Redundant `inertia_share clear_history:` across ~50 controllers

- **Locations**: ~50 controllers under `app/controllers/base/{app,com,org}/**/*.rb`
- **Detail**: Emits an unused `props.clear_history` prop (Inertia uses top-level
  `page.clearHistory` from `InertiaRails::Renderer`) and forces session loading on public routes.
- **Remediation**: Remove `inertia_share clear_history:` across controllers.

## 7. Broad `:https` scheme sources in CSP `style-src`, `style-src-elem`, `img-src`, and `font-src`

- **Location**: `config/initializers/content_security_policy.rb:68`, `78`, `95`, `102`
- **Remediation**: Remove bare `:https` and restrict to `:self` plus explicit `PUBLIC_ASSET_URL`
  or required first-party origins.

## 8. `ENV.fetch` calls with code-side fallback defaults

- **Locations**: `config/application.rb:208-209`, `config/environments/production.rb:72`,
  `config/environments/development.rb:253`, `config/environments/test.rb:147`,
  `config/database.yml:20`, `config/puma.rb:45`, `config/queue.yml:16, 72`,
  `app/services/sign_risk_engine.rb:46`, `app/values/oidc_client_registry.rb:199`,
  `lib/local_environment.rb:14`, and rake tasks under `lib/tasks/`.
- **Remediation**: Use one-argument `ENV.fetch("NAME")` for required settings and `ENV["NAME"]`
  with explicit `nil` handling for optional settings.

## 9. `.gitignore` does not ignore `.env.*` variants

- **Location**: `.gitignore:12-14`, `42`, `226-227`
- **Detail**: Line 12 (`#/env*`) is commented out; files such as `.env.production` or `.env.staging`
  are not ignored.
- **Remediation**: Add `/.env.*` (preserving `!/.env*.erb` / `!/.env.example` if needed).

## 10. Unconditional `*.localhost` route constraints and dev-only hosts in production `config.hosts`

- **Locations**: `config/routes/base.rb:8-9, 223-224, 294-295`, `config/routes/tech.rb:6`,
  `config/environments/production.rb:170-175, 191`
- **Detail**: `*.localhost` is listed in route constraints in all environments (reachable in
  production on the 4 health probe paths excluded by `config.host_authorization`), and production
  `config.hosts` includes the four dev-only `*-governance.umaxica.dev` tool hosts (`blazer`,
  `pghero`, `swagger`, `coverband`).
- **Remediation**: Gate `*.localhost` on `!Rails.env.production?` and remove the four dev-only
  diagnostic hostnames from `config/environments/production.rb`.

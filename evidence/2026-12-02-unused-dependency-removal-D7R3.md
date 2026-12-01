# Unused gem and bun dependency removal

Date: 2026-12-02 HEAD: `8a04fe1b98fa7588376ee1ed85d1810938fec2fa` Scope: `Gemfile`, `Gemfile.lock`,
`config/initializers/cors.rb`, `package.json`, `bun.lock`. Extensive pre-existing uncommitted
changes (including earlier `Gemfile.lock` edits) were preserved; the lockfile diffs below were taken
against backups made immediately before this change. Environment construction is recorded here, not
in the test suite (`adr/no-test-suite-for-environment-construction.md`).

## Removed gems: 16

`counter_culture`, `money-rails`, `pg_search`, `mobility`, `pagy`, `discard`, `store_attribute`,
`store_model`, `image_processing`, `ruby-vips`, `rqrcode`, `stripe`, `svix`, `rubydex`,
`openid_connect`, `rack-cors`. Their Gemfile description comments were removed with them.

Selection: no constant, DSL call (`translates`, `monetize`, `include Discard`, `.kept`,
`store_attribute`, `PgSearch`) or explicit `require` in `app/`, `lib/`, `config/`, `bin/`, `test/`
or `Rakefile`, including untracked files. `config/initializers/cors.rb` contained only a
commented-out `Rack::Cors` template and was deleted with `rack-cors`.

`bundle lock --local` removed only lines (no additions relative to the pre-change lock), dropping
the gems above and their now-orphaned dependencies (for example `money`, `monetize`, `rack-oauth2`,
`json-jwt`, `webfinger`, `chunky_png`, `rqrcode_core`). `rubydex` remains in the lock as a
transitive dependency of a development tool (`>= 0.1.0.beta10`).

Kept by the owner's decision: `sha3` (only a bare `require "sha3"` in
`app/controllers/concerns/preference_base.rb`; digests use OpenSSL `SHA3-256`). Kept for review:
`marginalia` (side-effect-only), `rails-pg-extras` (rake tasks), `aws-sdk-kms` (hosted signing noted
as unavailable in `app/adapters/base_fapi_visa_client.rb`), `ostruct` (one test file).

## Removed bun package: 1

`@vitest/browser-playwright` (no Vitest browser mode configured). `bun remove` changed only that
`package.json` line; `bun.lock` lost it and its orphaned dependencies (`@vitest/browser`,
`@vitest/ui`, `sirv`, `ws`, `pngjs` and others).

Not removed: `@redocly/cli`, `@vitest/coverage-v8`, `oxlint-tsgolint` (used by scripts or
configuration) and `oxc-transform-react`.

## oxc-transform-react aligned with its peer range

`@vitejs/plugin-react@6.3.0` declares the optional peer `oxc-transform-react` as
`>=0.152.0 <0.157.0`, while `^0.157.0` resolved to `0.157.0`. The dependency is now `~0.156.0`
(installed `0.156.0`, the newest release inside the range). `bun run build` passed and printed
`vite:react-compiler` diagnostics; 28 built assets under `public/vite` contain the compiler's
`react.memo_cache_sentinel` marker, so the compiler path is active. The same diagnostics appeared
with `0.157.0`, so the out-of-range version was also running; the change removes the unsupported
combination rather than restoring a disabled compiler. `typecheck` passed and Vitest passed (69
files, 576 tests).

## Checks

- `bundle check`: dependencies satisfied. `bundle install` and `bun install` completed
  (`bun install`: no changes).
- `bin/rails runner` with `Rails.application.eager_load!` in development: booted and eager-loaded. A
  production-mode runner stopped at the existing "Production database is not configured"
  precondition before loading gems, so it is not evidence either way.
- JavaScript: `typecheck`, `deadcode` (knip), `test` (69 files, 576 tests) and `build` passed.
  `format:check` failed on `gait/pages/base/app/organizations/membership_pages.test.tsx` and `lint`
  failed on `no-alert` in `src/features/base_identity/PasskeyShow.tsx`; both files are pre-existing
  uncommitted work not touched here.
- Development server restarted (`direnv exec . bin/dev`). Puma on 3020 and Vite on 3026 listened.
  Observed: `/browser?ri=jp` 200 on Base App, Org and Com hosts; `/?ri=jp` 404 on all three;
  `/dashboard?ri=jp` 401 without an HTML Accept header and 303 with `Accept: text/html` on Base App,
  404 on Base Com.

## Not completed

The full Rails suite was not rerun after this change: another session held the test database lock
with a full run that had loaded the previous bundle.

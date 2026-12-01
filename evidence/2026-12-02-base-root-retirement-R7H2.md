# Base Home retirement cleanup

Date: 2026-12-02 HEAD: `8a04fe1b98fa7588376ee1ed85d1810938fec2fa` Scope: remove code and tests that
still assumed a Base app/com/org Home (`/`). The owner confirmed on 2026-12-02 that the Home was
removed on purpose (routes dropped in `f5584d1ef`) and will not be restored. Extensive pre-existing
uncommitted work in the worktree was preserved. Nothing committed.

## Changes

- `Base::App::RootsController` and `Base::Org::RootsController`: removed the unreachable `index`
  action, `root_landing_props` and the `SessionBoundaryNotFound` include. Both now declare
  `AUTHENTICATION_MODE = :private` and serve only `show` (Dashboard).
- Removed `Base::Com::RootsController`, `SessionBoundaryNotFound` (only Home used it), the Base
  `roots/index.tsx` Inertia pages and `landing.thin_endpoint` (en/ja). `RootLanding` is kept: the
  untracked `src/pages/base/app/guests/show.tsx` still uses it; only the root-page block was removed
  from `gait/features/landing/root_landing.test.tsx`.
- Tests: Home-only cases were deleted; `/` is asserted to answer 404 on each Base host. Open-page
  contracts Home used to carry (request id, region canonicalization, refused credential detachment,
  CSRF meta token, no-store, rate limit, CSP cookie, Jump `rt` return landing, layout title) were
  moved to each surface's anonymous `/browser` page. New
  `test/controllers/base/{app,org,com}/browsers_controller_test.rb`; Base Com database-isolation and
  injected-cookie checks moved there. The "brand title alone" case was dropped: no title-less Base
  page remains.
- Docs: amendment added to `adr/home-dashboard-authentication-boundary.md`; AC-3 of
  `specs/global-region-canonicalization/spec.md` updated.

## Checks

- Focused runs of every touched test file: green, except failures that predate this change (`exit`
  routes in `AppRailsEdgeOwnershipContractTest`, `/guest` in `BaseExperienceRouteContractTest`,
  singular-route and `NeutralRpEntryContractTest` catch-all cases, `BaseAppH3Message` missing in the
  H3 ingress test).
- `bin/rubocop` on touched Ruby: no new offenses. Two existing offenses remain on an untouched line
  of `test/controllers/csp_violation_reports_controller_test.rb`.
- `bun run deadcode` passed. `bun run test`: 575/576; the failure and the `format:check`, lint and
  typecheck errors are in `gait/pages/base/app/identity/social_unlink.test.tsx` and
  `membership_pages.test.tsx`, driven by a concurrent Turnstile edit to
  `src/pages/base/app/identity/social/edit.tsx` in another session.
- Full suite, `direnv exec . bin/rails db:test:prepare` then `direnv exec . bin/rails test`:
  - before (same day, before this cleanup): 8073 runs, 135 failures, 123 errors
  - after: 8057 runs, 99 failures, 85 errors
  - Two tests fail now that did not before: `BaseAppSocialLinkCompletionTest` (unstubbed Turnstile
    from the concurrent edit) and `RpCellSessionRevokerConcurrencyTest` (passes alone; flaky).
  - No remaining failure reports `unknown_host` from a Base Home request.

## Remaining failure groups (not addressed here)

- `ClientWithdrawalCeremony` model deleted in `0ba421dae` while
  `Client#client_withdrawal_ceremonies` and several tests still reference it.
- `exit/*` controllers lack the shared controller concerns and runtime-role ownership.
- `identifier rotation function owner is invalid`, missing `ChronicleRetentionPolicy` seeds,
  `AcmeSelectorSurfaceConfig#account_class`, missing translations, withdrawal lifecycle states.

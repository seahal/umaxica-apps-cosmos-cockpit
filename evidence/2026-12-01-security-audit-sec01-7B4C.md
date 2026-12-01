# SEC-2026-11-29-01 Verification Attempt

## Context

- Audit target: `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus the pre-existing working-tree
  changes described by the finding.
- Repository HEAD during this attempt: `8a04fe1b98fa7588376ee1ed85d1810938fec2fa`.
- Date: 2026-12-01.
- The working tree already contained extensive unrelated changes. Existing changes in the route
  inventory, security documentation, and integration tests were preserved.

## Changes Made

- Added narrow public-entrypoint categories and route assertions for the registration handoff
  receivers and the Access client-authentication-proof endpoint.
- Removed the forgery-protection exemption from the retired registration POST and added cross-site
  refusal and valid-CSRF coverage.
- Put explicit `authorize!` calls in both session-revocation actions. The first-method actions
  remain protected by their shared pre-action authorization callback and are narrowly recorded in
  the action-policy inventory.
- Added anonymous-request coverage for email and TOTP first-method admission and completion, plus
  other-session revocation.
- Added first-method admission and email/TOTP completion checks rejecting a different actor and a
  different RP session before the owning actor/session succeeds; existing assertions retain replay
  coverage.
- Added invalid encrypted H1 registration-proof rejection coverage; existing assertions retain
  valid-proof success and replay coverage.
- Expanded the public-entrypoint contract with the H1/H5 caller proofs, ceremony and browser
  binding, rate limits, failure responses, retired POST CSRF behavior, and Access proof API
  size/rate limits.

## Verification

- Passed: task-scoped `bin/rubocop` over the eight affected Ruby source and test files; eight
  inspected, no offenses.
- Passed: `git diff --check` after the scoped SEC-01 updates.
- Failed: repository-wide `bin/rubocop` inspected 3,135 files and reported 46 offenses outside the
  scoped SEC-01 files. No repository-wide autocorrection was run.
- Blocked before test execution: `direnv exec . bin/rails test test/unit/security test/security`
  because PostgreSQL at the configured `tmp/pg` socket did not respond.
- Blocked before test execution: `bin/rails test test/unit/security test/security` without the
  checkout environment because `PUBLIC_BASE_SERVICE_URL` was absent.
- `pg_isready` also reported no response.
- Unable to start the requested local dependencies: Podman could not initialize its runtime in this
  environment; Docker has no running daemon. No database reset or data cleanup was attempted.
- Controller and integration tests added or affected by this item were not run for the same database
  prerequisite.

## Disposition

SEC-2026-11-29-01 remains `Open` until its required security and controller tests pass. No test was
skipped, removed, or weakened. Resume verification in the repository's configured Dev Container with
the test PostgreSQL and Valkey services available.

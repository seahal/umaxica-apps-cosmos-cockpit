# Base App provider pages and unlink state

Verified against HEAD `ee7adee90d120666a83dc8d20065fa5b27773aa0` with uncommitted work,
including pre-existing changes, copied to a temporary workspace. Database commands ran on
PostgreSQL 18.7 in a disposable, network-isolated container.

- `RAILS_ENV=test bin/rails db:create` and `bin/rails db:test:prepare` reconstructed the writer
  databases. The first state-migration attempt was refused by Strong Migrations because validation
  shared the replacement lock. After separating the short replacement transaction from validation,
  the dedicated App Zenith database was recreated and the final migrations ran from empty.
- `db:migrate:down:app_zenith` and `db:migrate:up:app_zenith` at version `20261123090748`
  succeeded. A rollback with a synthetic `unlinked` row reported `ActiveRecord::MigrationError`
  with the row ID and preserved the row and validated constraint. The generated App Zenith dumps
  matched after migration and reapplication. The before/after generated delta supplied the state
  constraint and migration receipt in the worktree dump.
- The provider controller, identity hub, scope catalog, client external identity models,
  withdrawal anonymizer, CSRF strategy guard and lifecycle state-write guard passed together:
  45 tests, 816 assertions, zero failures, errors or skips. Earlier iterations exposed a Ruby
  request-test syntax error and an incomplete CSRF test fixture. The final test submits the real
  confirmation's token through an ordinary form POST with method override.
- The isolated Playwright Chromium fixture passed at 375 and 1280 CSS pixels. It used the Base App
  stylesheet and checked provider links, the revoked and missing states, confirmation and inline
  refusal text, Tab and Shift-Tab order, and Enter form submission. The fixture intercepted the
  request locally. The request test independently verified the Rails response. Native Apple
  Full Keyboard Access and platform-specific shortcuts were outside the Chromium check.
- Scoped RuboCop passed for all ten affected Ruby files. Full RuboCop reported 71 offenses on
  unchanged files. Scoped frontend format passed. Full `bun run check` stopped on pre-existing
  formatting in `src/inertia/surface.ts`. Separate lint and type checking reported pre-existing
  imports of removed withdrawal pages from two existing Identity UI test files. No ERB was edited.
- `db:verify_no_schema_drift` reported the same 16 dump paths as the prior provider-cardinality
  verification. The generated change for this migration was checked independently. The
  existing broad drift was left for its owning changes.
- Passkey unit 2 is absent. No user unlink write, Step-Up challenge from this action, audit write,
  receipt reconciliation, or session race was implemented or claimed verified.

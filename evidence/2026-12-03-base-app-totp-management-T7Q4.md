# Base App TOTP management verification

- Spec: `specs/base-app-totp-management/spec.md`
- HEAD: `3ba548cd108ef9e9b0509b3645038bc47aa576f5` plus uncommitted changes (TOTP addition and
  removal, first-enrollment `Referrer-Policy: same-origin`, `purpose` migration).
- Environment: local development host, PostgreSQL 18.7, env loaded with `direnv exec .`.

## Commands and observations

- `bin/rails db:migrate:app_zenith`: migrations `20261203120000` and `20261203120001` applied. The
  automatic structure dump rewrote unrelated `pg_attver` values, so only the `purpose` column, its
  check constraint and the two versions were added to `db/app_zenith_structure.sql` by hand.
- `bin/rails test test/models/client_totp_credential_test.rb test/operations/rp_first_method_enrollment_test.rb test/controllers/base/app/`:
  222 runs, 6 failures, 9 errors. The same 15 tests fail on the unchanged HEAD (Withdrawals, Groups,
  Memberships, RpSelector, RpRootFeatureRefusal, StandaloneCeremonyPages, BareController, and the
  first-method unauthenticated test that expects a redirect and gets 401). No new failure.
- `bin/rails test test/controllers/base/app/api/v0/client_authentication_proofs_controller_test.rb test/operations/rp_first_method_enrollment_test.rb test/models/client_totp_credential_test.rb`:
  57 runs, 0 failures.
- `bin/rubocop` on changed Ruby files and `erb_lint` on the admission view: no offenses.
- `tsc --noEmit`: no errors. `bun run check` stops at an existing `no-alert` lint error in the
  unchanged `src/features/base_identity/PasskeyShow.tsx`.
- `FirstMethodEnrollmentsTest` fails in isolation because single-process runs read an empty
  `test_app_zenith_replica_db`; it runs inside the larger parallel run above.

## Not verified

- Browser flow through Access (list → Step-Up → Access → list; detail → remove).
- Independent-connection concurrency tests for removal and addition races.
- Access repository tests; Access code was not changed.

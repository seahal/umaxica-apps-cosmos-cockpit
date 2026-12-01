# Persona public ID cutover verification

HEAD: `987bf8f96c19e28f57c9b928bad0dc4e503b77a0`

Scope: uncommitted Persona public ID key and column rename, form and API updates, request tests, and
the three affected structure-dump deltas. Unrelated worktree edits remain.

- A disposable local PostgreSQL 18.6 cluster restored the three baseline structures with unsupported
  `pg_attver` annotations filtered at restore time. Each actual Rails migration applied, rolled
  back, and reapplied. One seeded row per table retained every value across each step. PostgreSQL's
  generated before and after dump differences showed the updated check constraints and group index.
  Restoring the updated snapshots produced the same schemas and migration receipts. The disposable
  server was stopped.
- `bun run test gait/features/sign_in_completion/pending_sign_in.test.tsx gait/pages/base_recovery_and_selectors.test.tsx gait/features/self_service/self_service_pages.test.tsx`
  passed 39 tests in three files.
- The resolver was exercised with Action Controller parameters in a Bundler Ruby process. Eight
  cases passed, covering missing values, new and old keys, matching keys, and rejection of
  conflicts, array and hash inputs, and explicit null. Scoped RuboCop, Ruby syntax checks, and
  `git diff --check` passed.
- The focused Rails request tests and `bin/rails db:verify_no_schema_drift` could not boot because
  `PUBLIC_BASE_SERVICE_URL` was missing. The migration drill does not establish full application
  boot, full schema reconstruction, or deployed sign-in behavior.
- The adjacent Access checkout has RP selection validations that refer to the old column. Its
  observed session checks use only the session foreign key. Shared deployment remains subject to
  confirming Access writer usage and coordinating the affected release if needed.

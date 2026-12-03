# Client external identity provider uniqueness

Verified against HEAD `ee7adee90d120666a83dc8d20065fa5b27773aa0` with the uncommitted
worktree copied into a temporary workspace. PostgreSQL 18.7 ran in a disposable, network-isolated
container. The configured development databases and the ordinary test databases were excluded.

- `RAILS_ENV=test bin/rails db:create` and `db:test:prepare` reconstructed the writer databases
  from empty databases. The disposable catalog also contained the required replica database names.
- Migration `20261123084735`, its targeted rollback, and its targeted reapplication succeeded.
  A separate rollback with one synthetic Client holding both providers failed with
  `ActiveRecord::MigrationError` and listed both row IDs. The two rows and the valid composite
  index were still present after refusal.
- `db:schema:dump:app_zenith` produced identical output after the first migration and after
  reapplication. The generated before/after delta contained the index definition and the migration
  receipt. That delta was applied to the existing worktree dump to preserve its unrelated changes.
- The requested model tests passed (11 tests, 62 assertions). The four related test files passed
  (28 tests, 312 assertions). Both groups had zero failures, errors, or skips. The pre-change model
  and test files from HEAD, with the previous index, passed 37 tests and 364 assertions on the
  same surrounding worktree. The first post-change run found one obsolete cross-provider
  rejection expectation. It passed after changing that case to assert same-provider rejection.
- RuboCop passed for all four changed Ruby files.
- `db:verify_no_schema_drift` reported drift across 16 dumps. The app Zenith worktree dump already
  differed from clean reconstruction with the generated change removed. The migration-specific
  generated delta matched the change in the worktree, including the unchanged subject index and
  release trigger.

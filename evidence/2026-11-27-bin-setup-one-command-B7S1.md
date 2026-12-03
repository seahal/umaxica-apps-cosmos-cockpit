# bin/setup One-Command Verification

- Date: 2026-11-27
- HEAD: `0ba421dae9c60a5dceb0a88b067ee726deac654d`
- Uncommitted changes: yes (`bin/setup`, `README.md`, plus pre-existing unrelated worktree changes)

## Checks Run

1. `bin/rubocop --force-exclusion bin/setup`
   - Result: exit 0 (`0 files inspected, no offenses detected`).
2. `bin/setup --skip-server` (without `direnv`)
   - Result: exit 1 (fail-fast as expected).
   - Output:
     `[bin/setup] ERROR: Missing environment variables: PORT, POSTGRESQL_HOST, POSTGRESQL_PRIMARY_HOST_PORT, VALKEY_CACHE_HOST, VALKEY_CACHE_PORT. Run direnv allow and execute bin/setup from a direnv-allowed shell (see .envrc).`
3. `direnv exec . bin/setup --skip-server`
   - Result: exit 0.
   - Verified: prerequisites check, credential/environment check, `bundle check`,
     `bun install --frozen-lockfile`, `bin/rails db:prepare`, `bin/rails db:seed`,
     `RAILS_ENV=test bin/rails db:prepare`, `bin/rails log:clear tmp:clear`, and setup summary
     output.

## Not Verified

- Interactive `--reset` confirmation prompt and `exec("bin/dev")` handoff were not executed
  separately because the dev server is already running on port 3020.

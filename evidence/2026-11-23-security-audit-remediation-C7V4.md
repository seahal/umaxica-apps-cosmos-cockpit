# Selected Security Audit Remediation Evidence

Revision: `ee7adee90d120666a83dc8d20065fa5b27773aa0`.

The working tree contained 569 staged, unstaged, and untracked status entries before this evidence
record, including unrelated work. Results below reflect that working tree. No files were staged,
reset, or cleaned.

## Implementation disposition

AC-1 through AC-9 have code changes and focused regression coverage. AC-10 remains unchanged while
the user reviews the required before/after JWT claim-shape approval. The proposed change needs no
schema migration or Access/Visa change, but changes the internal claim type and invalidates tokens
issued before rollout.

## Verification

- Three task-scoped `bin/rubocop` runs inspected 65 files across middleware/observability,
  API/controller gates, authentication, logout, and focused tests; no offenses were found.
- Repository-wide `bin/rubocop` exited 1: 3,037 files inspected, 59 offenses, 44 autocorrectable.
  No auto-correction was run. The working tree contains extensive changes beyond this remediation.
- `bundle exec erb_lint --lint-all` passed: 2,249 files, no ERB errors.
- Focused Ruby syntax checks passed for `config/application.rb` and the three custom middleware and
  observability library files. Direct redactor/Sentry and OpenTelemetry SDK export checks passed.
- `direnv exec . bin/rails middleware` passed in development and showed
  `TrustedForwardedHeaders` at middleware index 0. Production middleware construction could not
  boot because no production database provider is configured (`config/application.rb:20`).
- Focused Rails Minitest execution exited during test database preparation at
  `ActiveRecord::Migration.maintain_test_schema!`; the configured PostgreSQL socket under `tmp/pg`
  was unavailable. No test cases ran. Docker access returned permission denied, and Podman could
  not use its configuration because `/run/user/1000/libpod` is read-only, so the documented test
  services could not be started from this environment.
- `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error` failed before scanning because
  the repository wrapper's `--ensure-latest` lookup raised `undefined method 'date' for nil`.
  Running Brakeman directly completed the scan but exited 3 under `--exit-on-warn`: four weak
  confidence `Unscoped Find` warnings at `app/operations/client_withdrawal_export_operation.rb:93`,
  `app/operations/rp_passkey_enrollment_candidate_receiver.rb:62`,
  `app/operations/rp_social_link_exchange_operation.rb:24`, and
  `app/queries/client_secret_identity_resolver_query.rb:21`.
- Scoped `git diff --check` passed for the remediation files. Repository-wide `git diff --check`
  reports a separate blank line at EOF in
  `adr/sign-neutral-entry-and-logout-target-authorization.md:116`.

No production deployment or production middleware behavior was verified.

# Selected Security Audit Remediation Follow-up

Revision: `ee7adee90d120666a83dc8d20065fa5b27773aa0`.

The working tree still contains extensive unrelated staged, unstaged, and untracked changes. All
results below describe the current working tree; no changes were staged, reset, or cleaned.

## AC-10 disposition

Before: `{"rp_session_id":"<21-character public_id>"}`
After: `{"rp_session_id":12345}`

The issuer sources the integer from the validated active session row's `id`. Both
`db/rp_base_app_structure.sql` and `db/rp_base_org_structure.sql` declare `rp_sessions.id` as
`bigint` and `public_id` as `varchar(21)`. The browser cookie path still uses `public_id` through
`OidcCallback` and `BaseRpSessionAuthenticator`; those files were not changed. The verifier uses
the realm-selected session class and rejects strings, non-integers, nonpositive IDs, and values
above signed-bigint range before querying by `id`.

Issuer callers found in this repository are the local Avatar, Membership, Org Admin, and Tech
capability clients. No external Access/Visa consumer was found. The change requires no schema
migration or Access/Visa modification. It intentionally rejects previous string-claim tokens;
issuer and verifier versions must be deployed together without mixed-version request routing.
Previous tokens had a maximum five-minute lifetime.

## Verification

- `bin/rubocop` on the issuer, verifier, profile registry, and protocol test passed (4 files).
  The prior task-scoped groups for AC-1 through AC-9 also passed (65 files).
- Ruby syntax checks passed for all four changed Ruby files.
- `direnv exec . bin/rails test test/adapters/base_api_authority_token_protocol_test.rb` failed
  during `ActiveRecord::Migration.maintain_test_schema!` because the configured PostgreSQL socket
  at `tmp/pg` has no responding server. No test cases ran. Docker has no daemon socket, Podman
  cannot access its read-only runtime directory, and PostgreSQL server binaries are not installed
  in this environment.
- Repository-wide `bin/rubocop` exited 1: 3,037 files inspected, 59 offenses, 44 autocorrectable.
  The task-scoped code checks passed; no autocorrection was run.
- `bundle exec erb_lint --lint-all` passed: 2,249 files, no ERB errors.
- `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error` failed before scanning because
  the repository wrapper's `--ensure-latest` lookup raised `undefined method 'date' for nil`.
  Direct `bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error` scanned the
  current tree but exited 3 for four weak-confidence `Unscoped Find` warnings at
  `app/operations/client_withdrawal_export_operation.rb:93`,
  `app/operations/rp_passkey_enrollment_candidate_receiver.rb:62`,
  `app/operations/rp_social_link_exchange_operation.rb:24`, and
  `app/queries/client_secret_identity_resolver_query.rb:21`.
- Development middleware order remains verified with `direnv exec . bin/rails middleware`:
  `TrustedForwardedHeaders` is index 0. Production middleware boot remains blocked by missing
  production database configuration.
- Scoped `git diff --check` passed. Repository-wide `git diff --check` still reports a blank line
  at EOF in `adr/sign-neutral-entry-and-logout-target-authorization.md:116`.

No production deployment or mixed-version rollout was verified.

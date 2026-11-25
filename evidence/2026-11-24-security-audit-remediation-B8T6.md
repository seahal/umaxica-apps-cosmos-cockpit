# Selected Security Audit Remediation Closeout

Revision: `ee7adee90d120666a83dc8d20065fa5b27773aa0`.

All checks below ran against this uncommitted worktree. The worktree had 584 staged, unstaged, or
untracked status entries at closeout; unrelated changes were preserved. No staging, reset, clean,
or discard operation was performed; existing staged and unstaged content was preserved. The test
database was not reset. Category 4 mounted Rack management tools and `RISK_ENFORCEMENT_DISABLED`
were not changed.

## Focused runtime verification

Command: `direnv exec . env PARALLEL_WORKERS=1 bin/rails test` with the 18 task regression paths
listed in [the preceding closeout record](2026-11-24-security-audit-remediation-closeout-G6R1.md).
This was rerun after adding empty fixture cleanup for passkeys and credential records.

Result: 219 runs, 1,811 assertions, 0 failures, 0 errors, 0 skips. Coverage includes:

- `ObservabilityRedactor` request/header identifiers and telephone, JWK, and recovery-code values;
  Sentry exception messages, frame variables, contexts and transactions; OpenTelemetry finishing,
  events, semantic-convention attributes and scrubbed OTLP export.
- Forwarded-header removal for untrusted peers and preservation through trusted proxies; Jump return
  rate-limit order, JWKS refetch/cache protection and issuer verification.
- FQDN rejection, API request boundaries at 119/120/121 and required callback registration for all
  26 owner APIs plus `TechCapabilityChecksController`.
- Existing-session and internal-token rejection after administrative lock; TOTP failure counts at
  four/five/six and immediate revocation of an already-over-limit credential; successful Secret
  authentication after failed comparisons; integer `rp_session_id` and verifier boundary rejection.
- Visa logout cookie clearing, `Clear-Site-Data` and `409 Conflict` for a newer session. Visa and
  Jump used local service stubs; no live provider or browser was involved.

The Visa logout file also passed independently: 6 runs, 131 assertions, 0 failures/errors/skips.
The tightened no-store/rate-limit callback invariant passed independently: 8 runs, 22 assertions,
0 failures/errors/skips.

## Full Rails suite

Command: `direnv exec . env PARALLEL_WORKERS=1 bin/rails test`.

The first attempt stopped after 102 runs, 204 assertions, and 57 fixture-load errors. All observed
errors were the `client_passkeys.user_id=980190963` foreign-key violation. Added empty cleanup
fixtures for `client_passkeys` and `client_passkey_credential_records`; the earlier failing
`operator_preference_date_format_option_test.rb` then passed (5 runs, 5 assertions).

The subsequent full run continued to encounter failures in unrelated test areas and was interrupted
after 895.5 seconds. Minitest reported 4,504 runs, 21,282 assertions, 34 failures, 1,501 errors,
and 0 skips at interruption. The output was dominated by fixture-load `ActiveRecord::InvalidForeignKey`
errors, with other exception types including strict-loading violations, `NameError`, `NoMethodError`,
and missing attributes. Examples included passkey strict loading, view title declarations, and
withdrawal controller routes. None occurred in the focused 219-test set. No database reset or
broader fixture cleanup was performed; the test database cloner's documented reset boundary was
preserved.

## Middleware and callback order

Commands: `direnv exec . bin/rails middleware` and
`direnv exec . env RAILS_ENV=test bin/rails middleware`; both exited 0.

- Development starts with `TrustedForwardedHeaders` (index 0), then `ViteRuby::DevServerProxy`,
  `Rack::MiniProfiler`, `BaseSignResponseCacheControl`, and
  `ActionDispatch::HostAuthorization`.
- Test starts with `TrustedForwardedHeaders` (index 0), then `ViteRuby::DevServerProxy`,
  `BaseSignResponseCacheControl`, `ActionDispatch::Static`, and `Propshaft::Server`.
- `ActionDispatch::SSL` does not appear in either stack. Production middleware construction failed
  during boot because no production database provider is configured (`config/application.rb:20`).
- Runtime inspection of the Tech capability controller callback chain showed
  `apply_default_no_store`, `enforce_fqdn_availability!`, then the Rails rate-limit callback. The
  duplicate leading `prepend_before_action :apply_default_no_store` was removed.

## Static and security checks

- Task-scoped `direnv exec . bin/rubocop` over 16 changed Ruby files passed with no offenses.
- Repository-wide `direnv exec . bin/rubocop` exited 1 after inspecting 3,037 files: 59 offenses,
  44 autocorrectable. The 16 task-scoped files were clean.
- `direnv exec . bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error` exited 1 before
  scanning because `ensure_latest` raised `undefined method 'date' for nil`.
- Direct scan `direnv exec . bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error`
  exited 3 with four weak `Unscoped Find` warnings at
  `app/operations/client_withdrawal_export_operation.rb:93`,
  `app/operations/rp_passkey_enrollment_candidate_receiver.rb:62`,
  `app/operations/rp_social_link_exchange_operation.rb:24`, and
  `app/queries/client_secret_identity_resolver_query.rb:21`. The preceding verification record
  reported the same four warnings.
- Scoped `git diff --check` and trailing-whitespace checks on the changed task files and new fixture
  files passed. A repository-wide `git diff --check` still reports the unrelated existing blank line
  at `adr/sign-neutral-entry-and-logout-target-authorization.md:116`.

## Remaining acceptance

The focused local behavior for all ten items is verified. The full Rails suite remains open because
its interrupted run had broad fixture foreign-key errors and unrelated failures. The repository-wide
RuboCop and Brakeman gates retain the findings above. Production middleware construction, live
Visa/Access behavior, deployed Access-to-RP revocation delivery, and real-browser behavior were not
verified. No deployment or mixed-version rollout was performed.

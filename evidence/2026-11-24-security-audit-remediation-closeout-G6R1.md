# Selected Security Audit Remediation Verification Closeout

Revision: `ee7adee90d120666a83dc8d20065fa5b27773aa0`.

The working tree contained 580 staged, unstaged, or untracked status entries while these checks
ran. Results describe that worktree. No changes were staged, reset, cleaned, or discarded. No test
database reset was performed. Category 4 management-tool and `RISK_ENFORCEMENT_DISABLED` work was
left untouched.

## Focused runtime verification

Command: `direnv exec . env PARALLEL_WORKERS=1 bin/rails test` with these paths:

- `test/unit/security/observability_redactor_test.rb`
- `test/lib/observability_redactor_step_up_keys_test.rb`
- `test/unit/security/sentry_initializer_test.rb`
- `test/unit/security/observability_span_scrubber_test.rb`
- `test/unit/security/opentelemetry_initializer_test.rb`
- `test/middleware/trusted_forwarded_headers_test.rb`
- `test/integration/jump_rt_return_verification_test.rb`
- `test/integration/jump_rt_issuer_jwks_authority_test.rb`
- `test/services/jump_rt/return_verifier_test.rb`
- `test/adapters/oidc_jwks_refetch_limiter_decision_test.rb`
- `test/security/invariants/fqdn_availability_registry_invariant_test.rb`
- `test/security/invariants/default_no_store_policy_invariant_test.rb`
- `test/resolvers/base_zenith_identity_resolver_test.rb`
- `test/adapters/base_api_authority_token_protocol_test.rb`
- `test/integration/fqdn_availability_gate_test.rb`
- `test/models/client_totp_credential_test.rb`
- `test/operations/client_authentication_proof_committer_test.rb`
- `test/integration/base_visa_logout_return_test.rb`

Result: 219 runs, 1,811 assertions, 0 failures, 0 errors, 0 skips. This final run included the
rate-limit invariant checking callback source locations against Rails' `rate_limit` macro. It also
covers API token `rp_session_id` type/range rejection, FQDN rejection and request limits at 119,
120, and 121, TOTP failures at four/five/six and pre-existing high counts, correct Secret acceptance
after failed comparisons, and administrative-lock rejection of an existing RP session and an
already-issued internal API token. Visa/Jump behavior used local service stubs.

The Visa logout file passed independently as well: 6 runs, 131 assertions, 0 failures, 0 errors,
0 skips. It covers local cookie deletion, `Clear-Site-Data`, cancellation behavior, and a 409 when a
newer browser session exists. The revised no-store/rate-limit controller invariant passed
independently after its final tightening: 8 runs, 22 assertions, 0 failures, 0 errors, 0 skips.

The full command `direnv exec . env PARALLEL_WORKERS=1 bin/rails test` was attempted and then
interrupted after repeated fixture-load errors: 102 runs, 204 assertions, 0 failures, 57 errors,
0 skips at interruption. Every observed error was `ActiveRecord::InvalidForeignKey` while fixtures
inserted `client_passkeys`, because `user_id=980190963` was absent from `clients`. The repository's
`test/support/parallel_test_database_cloner.rb` requires explicit authorization before resetting a
dirty test database; no reset was authorized or performed.

## Middleware and callback order

Commands: `direnv exec . bin/rails middleware` and
`direnv exec . env RAILS_ENV=test bin/rails middleware` both exited 0.

- Development starts: `TrustedForwardedHeaders`, `ViteRuby::DevServerProxy`,
  `Rack::MiniProfiler`, `BaseSignResponseCacheControl`, `ActionDispatch::HostAuthorization`.
- Test starts: `TrustedForwardedHeaders`, `ViteRuby::DevServerProxy`,
  `BaseSignResponseCacheControl`, `ActionDispatch::Static`, `Propshaft::Server`.
- Thus `TrustedForwardedHeaders` is index 0 in both stacks. `ActionDispatch::SSL` does not appear
  in either stack; test output also has no `ActionDispatch::HostAuthorization` entry.
- The Tech capability controller's before-action chain was read with
  `direnv exec . env RAILS_ENV=test bin/rails runner`; it begins with
  `:apply_default_no_store`, `:enforce_fqdn_availability!`, then the Rails rate-limit callback.
  The redundant leading `prepend_before_action :apply_default_no_store` was removed.
- `direnv exec . env RAILS_ENV=production bin/rails middleware` exited 1 during boot because
  `config/application.rb:20` requires a production database provider that is not configured.

## Static and security gates

- Task-scoped `direnv exec . bin/rubocop` over 15 Ruby files passed: 15 files inspected,
  no offenses.
- Repository-wide `direnv exec . bin/rubocop` exited 1: 3,037 files inspected, 59 offenses,
  44 autocorrectable. The previous verification record at the same revision also reported 59;
  current offenses are outside the task-scoped files.
- `direnv exec . bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error` exited 1 before
  scanning: Brakeman `ensure_latest` raised `undefined method 'date' for nil`.
- Direct scan `direnv exec . bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error`
  exited 3 with four weak `Unscoped Find` warnings at
  `app/operations/client_withdrawal_export_operation.rb:93`,
  `app/operations/rp_passkey_enrollment_candidate_receiver.rb:62`,
  `app/operations/rp_social_link_exchange_operation.rb:24`, and
  `app/queries/client_secret_identity_resolver_query.rb:21`. The prior verification record
  reported the same four warnings.
- Scoped `git diff --check` and trailing-whitespace checks on the updated backlog files produced no
  findings.

## Remaining verification

Production middleware construction, deployed Access-to-RP revocation delivery, live Visa behavior,
and real-browser behavior were not verified. The repository-wide Rails suite and security gate
remain open for the fixture foreign-key error, the existing RuboCop offenses, and the four Brakeman
warnings. No production deployment or mixed-version rollout was performed.

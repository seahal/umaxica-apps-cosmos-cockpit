# Step-Up contact addition

Cockpit HEAD at the start of the earlier enrollment work: `3ba548cd1`. This note covers the
uncommitted contact-addition follow-up.

## Landed

- Email and telephone addition use `CredentialEnrollmentController` purpose resolution. `addition`
  requires `settings_email_add` or `settings_telephone_add`.
- Telephone handoff routes: `/identity/telephone/enrollment` and `.../completion`.
- `RpFirstMethodEnrollment` accepts `settings_email_*` and `settings_telephone_*` operations.
  Completion replaces the effective contact under the Client lock, stores `VERIFIED` with
  `binding_finalized_at`, and writes release and finalize audit rows.
- `ADVANCED` may start an addition. First-method bootstrap stays limited to accounts with no Step-Up
  method.

## Checks

- `bin/rails test` for first-method enrollments and `rp_first_method_enrollment_test`: pass.
- `base_app_step_up_classification_test` still fails on the pre-existing `personas#index` gap.
- RuboCop on the touched enrollment and proof files: the multiple-comparison offense was corrected.
- Full `bin/rubocop`, `erb_lint`, and `bun` were not run.

## Not landed

- Access telephone OTP ceremony UI and SMS dispatch for addition.
- The required cross-app journeys (social sign-up, passkey Step-Up, contact addition,
  identifier-first passkey sign-in), stale-ceremony replay, and concurrent uniqueness tests.

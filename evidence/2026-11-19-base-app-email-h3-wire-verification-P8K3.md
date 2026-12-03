# Base App email sign-up H3 verification

Baseline: Governance `db62c1324`, Access `dd08964ba`.

The integration test posts a real encrypted H3 envelope to the historical confirmation URL.
Governance decrypts H3, verifies its PS256 signature and the separately signed credential record,
checks the route and browser binding, persists the exact signed record, and returns a signed H4.
The same H3 can be retried without creating another account or credential. The test uses ephemeral
keys, local key lookup, an isolated database, and a test substitute for Jump delivery.

- Governance: `bin/rails test test/integration/base_app_email_h3_ingress_test.rb test/operations/base_app_email_h3_committer_test.rb test/operations/base_app_email_h3_concurrency_test.rb`
  passed with 5 tests and 54 assertions, including the completion and cancellation orderings.
- Access: the Base App email registration controller, birthdate, enrollment, signed answers, OTP
  operation and FAPI passkey tests passed with 13 tests and 101 assertions.
- The development Governance `app_registration_available` flag was off during the readiness check
  and was left off. Live SES delivery, real browser enrollment and H3, and final Base session
  establishment still need one end-to-end attempt.

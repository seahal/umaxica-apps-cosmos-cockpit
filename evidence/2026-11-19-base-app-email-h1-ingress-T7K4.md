# Base App email sign-up H1 ingress

Baseline: Governance `48b7f16c8`, Access `ca2f99e8e`.

A request test with an encrypted H1 and a valid detached PS256 signature reached Base's
identifier rate limit and exposed a request-time NameError. The store is a class-level accessor.
The action now uses that accessor before reserving the registration.

With the fix, the historical confirmation GET verifies and decrypts H1, creates the pending
registration and H3 reference, and sets the browser binding cookie. It creates no account,
email, or passkey yet. It returns 303 to Jump with a signed H2 addressed to the historical Auth
email guard. The response URL and ticket fit their configured size limits. The test uses temporary
H1 keys and fixture Auth key lookup, with actual H2 signing and Jump ticket issuance.

Command: `bin/rails test test/integration/base_app_email_h3_ingress_test.rb test/operations/client_registration_start_committer_test.rb test/operations/base_app_email_h3_committer_test.rb test/operations/base_app_email_h3_concurrency_test.rb`.
Result: 7 tests, 85 assertions, no failures, errors or skips.

The live browser test still requires working SES SMTP credentials. This run did not send email
or traverse the public Jump service.

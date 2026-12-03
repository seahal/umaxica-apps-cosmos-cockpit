# NORMAL Step-Up guidance, last-method removal, and login_required sign-in

HEAD: `3ba548cd108ef9e9b0509b3645038bc47aa576f5` (uncommitted changes on top).

## Change

`StepUpUnavailableCauseQuery` classifies an empty Step-Up method list:

- no credential history and a session that cannot bootstrap (including a Secret session): ask the
  person to sign in again with an eligible method
- only Email OTP is configured and `step_up_otp_locked_until` is still in the future: say the lock
  is temporary
- history exists and nothing is usable: the existing recovery copy, with a link to
  `/identity/mfa/reset` on the passkey enrollment page and on `/verification`

Those responses are HTTP 422 (or the verification page) and do not create
`ClientFirstMethodEnrollment` or `RpPasskeyEnrollment` rows.

Passkey, email, and TOTP removal already take the Client row lock before `AuthMethodGuard`. A
concurrent run of one of each left at least one usable Step-Up method and included a `:blocked`
result.

`login_required` still records the Step-Up as `REFUSED` and does not install evidence. App and Org
401 pages link to the realm sign-in entry. The return path is `RpTargetLinkUri.normalize` of the
stored return target. A bad `state`, a bad `issuer`, and a replay stay HTTP 409 and do not render
that link. The Base session cookie is left in place.

## Commands

```text
direnv exec . bin/rails test test/integration/step_up_required_response_shape_test.rb -n "/empty Step-Up methods|Secret-established/"
direnv exec . bin/rails test test/operations/rp_passkey_enrollment_finalizer_test.rb:566
direnv exec . bin/rails test test/operations/rp_step_up_callback_test.rb -n "/HTTP login_required/"
direnv exec . bin/rails test test/integration/base_app_step_up_classification_test.rb test/unit/security/action_policy_usage_test.rb
direnv exec . bin/rubocop <changed Ruby files>
direnv exec . bundle exec erb_lint app/views/shared/identity/step_up_login_required.html.erb app/views/base/app/identity/passkey_enrollments/new.html.erb
```

## Observations

- Empty-method and Secret-session enrollment examples: 2 runs, 331 assertions, 0 failures. Lock
  offsets of +1, 0, and -1 microseconds (with `Client.database_now` fixed) distinguish a temporary
  lock from an available email.
- Cross-method removal: 1 run, 5 assertions, 0 failures after the worker set `lock_timeout` to 15s
  so the MFA refresh after commit can wait for the other Client lock.
- HTTP `login_required` for App and Org: 2 runs, 54 assertions, 0 failures.
- Classification and Action Policy scans: 7 runs, 481 assertions, 0 failures.
- RuboCop on the changed Ruby files and erb_lint on the two changed templates: no offenses.
- `test_concurrent_Normal-mode_passkey_removals_preserve_the_last_verification_method` returned
  `{blocked: 2}` in this working tree. Those removal writers were not edited for this change.

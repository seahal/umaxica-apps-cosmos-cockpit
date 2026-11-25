# Step-up TOTP failure limit is too high

Status: TOTP failure boundaries at four, five, and six attempts and immediate revocation of an already-over-limit credential pass in the 219-run focused suite (2026-11-24). Repository-wide verification remains open: the Rails suite was interrupted at 4,504 runs, 21,282 assertions, 34 failures, and 1,501 errors; RuboCop reports 59 repository offenses and direct Brakeman reports four weak `Unscoped Find` warnings.

## Observation

Governance verifies TOTP codes in one place only: `verify_step_up_totp!` in
`app/operations/client_authentication_proof_committer.rb`, reached through the
`step_up_totp_verify` operation of `POST /api/v0/client_authentication_proofs`. Sign-up, sign-in
and the settings screens in this repository do not verify TOTP codes; `identity/totps` exposes
only `index` and `show`.

`ClientTotpCredential::MAX_CONSECUTIVE_FAILURES` is `100`
(`app/models/client_totp_credential.rb`). `record_totp_failure!` counts consecutive failures per
credential and revokes the credential at the limit; `record_totp_success!` resets the count.
`ROTP::TOTP#verify` is called without drift, so one six-digit code is valid per step, and
`after: last_otp_at` prevents replay. No time-based attempt limit exists beyond the API's
per-IP limit of 120 requests per minute.

## Risk

An attacker holding a stolen signed-in session can try up to 100 codes per credential, a success
probability of about 100 / 1,000,000. Step-up is the last defense after session theft, so the
budget should be small.

## Proposed direction

- Lower the limit to five consecutive failures and keep revocation followed by re-registration.
- Accepted side effect to confirm: a session holder can revoke the owner's TOTP credential with
  five wrong codes. The owner must have another registration path (for example passkey) to
  re-enroll.
- Decide whether a time-based limit is also needed; with five failures and revocation it is
  likely unnecessary.
- Align the limit with OTP checks owned by Visa (sign-up, sign-in, enrollment). Those are outside
  this repository; see `2026-11-22-step-up-email-otp-failure-ownership.md`.

## Verification when implemented

- Model boundary tests at four, five and six failures (`test/models/client_totp_credential_test.rb`
  already derives values from the constant).
- An operation test showing the fifth failure revokes the credential and a later correct code is
  refused.

## Context

Source inspected on 2026-11-22 at commit `ee7adee90d120666a83dc8d20065fa5b27773aa0`.
`client_totp_credential.rb` had no uncommitted changes; `client_authentication_proof_committer.rb`
had pre-existing uncommitted changes. Read-only inspection; no tests were run.

## 2026-11-23 implementation disposition

The active credential is revoked on its fifth consecutive failure; attempts at and beyond that
threshold cannot authenticate, while the persisted counter envelope remains compatible with
existing rows. Boundary and operation tests were added. Focused RuboCop and Ruby syntax checks
passed; Minitest is blocked before execution by the missing configured PostgreSQL socket.

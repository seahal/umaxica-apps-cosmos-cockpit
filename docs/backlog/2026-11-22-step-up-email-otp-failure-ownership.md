# Step-up email OTP failure tracking has no owner in Governance

Status: Deferred; recorded at the user's request on 2026-11-22. No implementation change is
authorized by this entry.

## Observation

- `app/operations/identity_step_up_email_verification_committer.rb` previously enforced five
  consecutive failures followed by a 15-minute lock (`MAX_FAILURES = 5`,
  `LOCKOUT_DURATION = 15.minutes`) by writing `client_emails.step_up_otp_failures` and
  `step_up_otp_locked_until`. Commit `eedf4f51e` (2026-11-13, "Checkpoint Cosmos split work in
  progress") deleted it.
- Visa now generates and verifies the step-up email code. Governance only delivers it:
  `deliver_step_up_email!` receives `otp_code` in the request claims and sends the mail.
- Governance still reads `step_up_otp_locked_until` in `deliver_step_up_email!`,
  `app/policies/step_up_available_methods.rb` and
  `app/queries/authentication_credential_inventory.rb`, but no code writes either column. The
  lock check therefore always passes.
- `2026-10-22-step-up-email-otp-delivery-limits.md` still links to the deleted committer.

## Risk

Whether step-up email codes have an attempt limit depends entirely on Visa, which is outside this
repository and was not inspected. If Visa does not limit attempts, step-up email codes can be
guessed without bound. The dead columns and reads also suggest a control that no longer exists.

## Decision needed

Choose one owner for email OTP failure tracking:

- Visa owns it: confirm Visa enforces a five-failure limit for step-up, sign-in and sign-up email
  codes, then remove the Governance columns, reads and stale backlog references.
- Governance owns it: add a verification-result operation so Visa reports failures and Governance
  writes the counter and lock, keeping the existing reads.

Apply the same five-failure policy as `2026-11-22-step-up-totp-failure-limit.md` and record the
ownership in the owning ADR or architecture document.

## Context

Source inspected on 2026-11-22 at commit `ee7adee90d120666a83dc8d20065fa5b27773aa0` with
pre-existing uncommitted changes in `client_authentication_proof_committer.rb`. The Visa
repository was not available. Read-only inspection; no tests were run.

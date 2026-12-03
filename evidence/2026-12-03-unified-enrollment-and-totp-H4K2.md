# Unified enrollment handoff

HEAD at start of this note: Cockpit `3ba548cd1`. The enrollment route move is uncommitted.

## What changed

Passkey, TOTP and email registration handoffs share `CredentialEnrollmentController`. Routes are
`/identity/{passkey,totp,email}/enrollment` and `.../enrollment/completion`.
`/identity/first_enrollments` is removed. Responses set `Cache-Control: private, no-store` and
`Referrer-Policy: same-origin`. HTML success is 303; JSON success is `{ location: }` without
rewriting the Location header. Purpose is chosen on the server. Email addition returns 422
unavailable. TOTP addition and removal stay on the existing attempt and `BaseAppTotpRemoval` paths.

## Commands

- `bin/rails test` for `first_method_enrollments_test`, passkey controller, credential lists,
  verifications, `base_app_totp_removal_test`, totps controller, and the enrollment-entry examples
  in `step_up_required_response_shape_test`: pass.
- `bin/rubocop` on the new enrollment controllers and the first-method test: no offenses.
- `base_app_step_up_classification_test` still fails on `base/app/personas#index` (neither C3 nor a
  Step-Up declaration). `action_policy_usage_test` still reports `create = new` aliases on emails,
  passkeys, telephones and totps. Neither file was given those actions by this change.
- Full `bin/rubocop`, `erb_lint` and `bun run check` were not run in this pass.

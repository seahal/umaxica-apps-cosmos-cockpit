# Base App TOTP management — Governance

HEAD: `3ba548cd108ef9e9b0509b3645038bc47aa576f5`

This change sits on the existing uncommitted TOTP work (purpose column, addition enrollment, removal
operation, and identity UI). Files touched for the remaining contract:

- `app/operations/rp_first_method_enrollment.rb`
- `app/operations/base_app_totp_removal.rb`
- `app/services/client_authentication_proof_coordinator.rb`
- `app/adapters/client_auth_api_request_verifier.rb`
- `app/values/client_auth_api_response_codec.rb`
- `app/controllers/base/app/identity/first_enrollments/admissions_controller.rb`
- `test/operations/rp_first_method_enrollment_test.rb`
- `test/operations/base_app_totp_removal_test.rb`
- `test/controllers/base/app/first_method_enrollments_test.rb`

## Behavior

Additional registration is `settings_totp_admission` / `settings_totp_candidate`.
`first_totp_candidate` and `first_method_admission` do not prove an addition, and the settings
operations do not prove a first-method attempt. A proved attempt is not handed out again. Slot
checks count `ACTIVE`, `INACTIVE`, and open addition attempts. `DELETED`, `REVOKED`, and `NOTHING`
do not consume a slot. Completion still commits under the Client lock and does not create Step-Up
evidence.

Removal rechecks the live RP session and Step-Up evidence under the Client lock. Evidence at
`auth_time + 299` seconds is accepted and `auth_time + 300` is refused. A last TOTP is refused. A
verified email allows removal only when the Security Mode still lists email as a Step-Up method.
`REVOKED` is terminal and is not deleted. Another Client's credential is not found. After one of the
last two TOTPs is removed, the second removal is blocked.

## Commands

- `bin/rails test test/operations/rp_first_method_enrollment_test.rb test/operations/base_app_totp_removal_test.rb`
  — 18 runs, 91 assertions, 0 failures.
- `bin/rubocop` on the changed Ruby operations, verifier, and coordinator — no offenses.
- `bundle exec erb_lint --lint-all` — no ERB errors (3499 files). Parser warned that it loads the
  Ruby 3.3 grammar under Ruby 4.0.10.
- `bun run test` — 71 files, 607 tests, passed.
- `bun run check` — format passed. Lint failed at `src/features/base_identity/PasskeyShow.tsx`
  (`no-alert` on `confirm`). That component already owned the confirm dialog; this change did not
  edit it. `TotpShow` reuses its removal control.

## Gap

A two-thread removal of the last two TOTPs hit PostgreSQL `lock_timeout` on the shared Client row
and the RP session binding (the MFA refresh takes the Client lock again after commit). The passing
test is the serialized pair: the first removal commits and the second is `:blocked`, leaving one
slot-consuming credential.

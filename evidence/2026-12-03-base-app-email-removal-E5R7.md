# Base App email removal verification

- Spec: `specs/base-app-email-removal/spec.md`
- HEAD: `3ba548cd108ef9e9b0509b3645038bc47aa576f5` plus uncommitted changes. This change adds
  `app/operations/base_app_email_removal_committer.rb` and its test, wires
  `Base::App::Identity::EmailsController#destroy`, adds the removal control to
  `src/features/identity/EmailSubscriptionEdit.tsx`, two locale keys per language, and doc updates.
  The working tree also carries unrelated uncommitted enrollment and TOTP work.
- Environment: local development host, env loaded with `direnv exec .`.

## Acceptance mapping

| AC   | Test                                                                                                                                                                                                                                                                                               | Disposition                                                   |
| ---- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
| AC-1 | `credential_lists_test.rb` "an email is removed only while another way to sign in remains" (no control after release, 404 on repeat), "another client's email cannot be removed"; committer test "a protected email is refused..." and "another client's email and a released email are not found" | passed                                                        |
| AC-2 | committer tests "removal accepts evidence at auth_time plus 299 seconds and refuses it at 300", "a revoked RP session cannot remove the email"                                                                                                                                                     | passed                                                        |
| AC-3 | committer test "the only way to sign in is kept in NORMAL"; controller test blocked branch (422, `blocked_reason`, no generic error)                                                                                                                                                               | passed                                                        |
| AC-4 | Client lock in the committer, same lock order as passkey and TOTP removal                                                                                                                                                                                                                          | not verified with independent connections                     |
| AC-5 | committer test "removal releases the email, records one released event and keeps the row as history" (one event, repeat finds nothing)                                                                                                                                                             | passed; lost-acknowledgement recovery not exercised           |
| AC-6 | binding released and no effective email after removal                                                                                                                                                                                                                                              | partially verified; Access sign-in and delivery not exercised |
| AC-7 | controller test (303 to the list, address absent from the response body)                                                                                                                                                                                                                           | passed                                                        |

## Commands and observations

- `bin/rails test test/operations/base_app_email_removal_committer_test.rb`: 6 runs, 0 failures.
- `bin/rails test test/controllers/base/app/identity/credential_lists_test.rb test/operations/base_app_email_removal_committer_test.rb`:
  13 runs, 2 failures. Both failures (`credential_lists_test.rb:33` and `:45`) assert that the
  telephone and email lists offer no add link. They come from the unrelated uncommitted
  `contact_addition_offered?` change, not from removal.
- `bin/rails test test/integration/step_up_required_response_shape_test.rb test/operations/base_app_email_removal_committer_test.rb`:
  95 runs, 13 failures, all in telephone, TOTP, first-method exemption and Secret bootstrap cases
  from the unrelated uncommitted enrollment work. Email destroy was removed from the read-only list
  because it is now available.
- `bin/rubocop` on changed Ruby files: no offenses.
- `bun run typecheck` and `bun run deadcode`: pass. `bun run check` stops at the existing `no-alert`
  lint error in the unchanged `src/features/base_identity/PasskeyShow.tsx`; the edit page reuses its
  `PasskeyRemoval` control.

## Not verified

- Browser flow: edit page → Delete → Step-Up → list.
- Independent-connection races (removal against removal or replacement) and lost-acknowledgement
  recovery.
- Access behavior after release (sign-in by the released address, OTP delivery).

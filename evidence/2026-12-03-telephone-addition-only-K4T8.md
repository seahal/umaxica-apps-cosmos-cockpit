# Telephone addition is not a first method

Cockpit HEAD: `3ba548cd108ef9e9b0509b3645038bc47aa576f5`. Access HEAD (unchanged by this pass):
`5a802c056e06a4abb0482b0879d42751852cd1d0`. Both repositories already had unrelated uncommitted
work. This pass edits only the telephone addition gate, `settings_telephone_add` purpose copy, and
the tests that cover them.

## Behavior

- `settings_telephone_add` on telephone inventory and telephone enrollment no longer sets
  `bootstrap: true`.
- The telephone list offers addition only when `available_step_up_methods` is present.
- A session with no Step-Up method that opens `/identity/telephones/new`,
  `GET /identity/telephone/enrollment/new`, or `POST /identity/telephone/enrollment` is refused with
  `auth.step_up.no_available_methods` and does not create `ClientFirstMethodEnrollment`.
- A session that already has a Step-Up method is challenged, then after fresh Step-Up evidence the
  enrollment is issued with purpose `addition` and `flow=addition`.
- `credential_scope_purpose` defines `settings_telephone_add` in English and Japanese.

## Commands

```sh
direnv exec . bin/rails test test/controllers/base/app/first_method_enrollments_test.rb:98
direnv exec . bin/rails test test/controllers/base/app/first_method_enrollments_test.rb:126
direnv exec . bin/rails test test/controllers/base/app/verifications_controller_test.rb:144
direnv exec . bin/rails test test/integration/base_app_step_up_classification_test.rb \
  test/unit/security/action_policy_usage_test.rb test/operations/rp_first_method_enrollment_test.rb
direnv exec . bin/rubocop \
  app/controllers/base/app/identity/telephones_controller.rb \
  app/controllers/base/app/identity/telephone/enrollments_controller.rb \
  app/controllers/base/app/identity/credential_enrollment_controller.rb \
  app/controllers/base/app/verifications_controller.rb \
  test/controllers/base/app/first_method_enrollments_test.rb \
  test/controllers/base/app/verifications_controller_test.rb
```

## Observations

- Telephone refusal and addition tests: pass (refusal 422, no enrollment row; addition issues
  `flow=addition` after Step-Up).
- `test_catalogued_Base_App_scopes_have_purpose_copy_in_both_locales`: pass.
- Classification, Action Policy usage, and `rp_first_method_enrollment_test`: 25 runs, 583
  assertions, 0 failures.
- RuboCop on the six files above: 0 offenses.
- `verifications_controller_test.rb:43` still fails on the pre-existing MFA recovery link. That
  expectation was left unchanged.
- Access was not modified. Completion of the issued telephone attempt remains the existing
  `RpFirstMethodEnrollment` addition path covered by `rp_first_method_enrollment_test`.

# TOTP and Passkey addition copy, without a recovery link

Cockpit HEAD: `3ba548cd108ef9e9b0509b3645038bc47aa576f5`. Access was not modified. The tree already
contained unrelated uncommitted work. This pass changes the TOTP and Passkey list gates, the Step-Up
page and Passkey enrollment refusal, the shared enrollment refusal template, AC-1, and the tests
that asserted the old recovery link or the old inventory Step-Up response.

## Behavior

- Normal mode shows the TOTP add entry for first-method bootstrap, or when a Step-Up method is
  available and a slot remains. The enrollment entrance still requires Step-Up outside bootstrap.
- A full slot count or Advanced mode uses the TOTP add-unavailable copy. No available method outside
  bootstrap uses `unavailable_step_up_message`.
- The Passkey list uses the same cause-specific message.
- `/identity/mfa/reset` is not linked from the Step-Up page or the Passkey enrollment refusal.
- HTML enrollment refusals render `credential_enrollments/unavailable` on `standalone_ceremony`.
  JSON refusals stay plain text. Passkey enrollment keeps its own template, without the reset link.

## Commands

```sh
direnv exec . bin/rails test \
  test/controllers/base/app/verifications_controller_test.rb \
  test/controllers/base/app/identity/credential_lists_test.rb \
  test/controllers/base/app/identity/passkeys_controller_test.rb \
  test/controllers/base/app/first_method_enrollments_test.rb \
  test/integration/base_app_step_up_classification_test.rb \
  test/unit/security/action_policy_usage_test.rb
direnv exec . bin/rails test test/integration/step_up_required_response_shape_test.rb
direnv exec . bin/rubocop <the eight Ruby files touched for this pass>
direnv exec . bundle exec erb_lint \
  app/views/base/app/identity/credential_enrollments/unavailable.html.erb \
  app/views/base/app/identity/passkey_enrollments/new.html.erb
```

## Observations

- The first Rails invocation, before the response-shape expectations were updated, reported 12
  failures, all in `step_up_required_response_shape_test.rb`. The other named files in that
  invocation had no failures. Those 12 cases expected a Step-Up challenge or a read-only form on
  inventory `new`/`create` and on TOTP `destroy`. Inventory `new`/`create` now redirect to the
  enrollment entrance, and TOTP removal is implemented. The expectations were updated to that
  behavior.
- After that update, `step_up_required_response_shape_test.rb`: 81 runs, 2690 assertions, 0
  failures, 0 errors.
- RuboCop on the eight Ruby files: 0 offenses. erb_lint on the two ERB files: no errors.

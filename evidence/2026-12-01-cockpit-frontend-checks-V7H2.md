# Cockpit frontend checks and broader regression run

Base HEAD `ab639197c5c01954ff79e6a65ef86d37b20d112d`. The checkout already had unrelated changes,
including the untracked membership page test and Experience work.

The withdrawal re-entry, new, and edit React modules were deleted in `0ba421dae` when the withdrawal
surface changed. Removed the test blocks that imported those retired screens. The active Rails
withdrawal contract still has coverage, including
`test/integration/client_withdrawal_retired_routes_test.rb`.

- `bun run test gait/pages/base/app/identity/identity_pages.test.tsx gait/pages/base/app/identity/identity_pages_interaction.test.tsx gait/features/experience/experience_settings.test.tsx`
  passed all 16 tests. Both typecheck steps passed. Targeted Oxlint and Oxfmt passed.
- `bun run check` stopped at formatting for the pre-existing untracked
  `gait/pages/base/app/organizations/membership_pages.test.tsx`. Running `bun run lint` separately
  found one remaining error. PasskeyShow uses native `window.confirm`. Replacing the native dialog
  would change the interaction, so that behavior decision remains open.
- `bin/rubocop` reported 46 pre-existing offenses across 3,135 files, the same total as before this
  cycle. The Ruby file changed in A and B passed targeted RuboCop.
- `bundle exec erb_lint --lint-all` passed with 3,499 files.

The prior evidence records the 232-test result without its file list or command. The following
broader run included the three reproduced failures and nearby credential, session, route, and
Inertia coverage. It returned 244 runs, 4,207 assertions, zero failures, and 34 fixture-load errors.
Every error was an existing `client_accounts` foreign-key violation during fixture setup.

```bash
PARALLEL_WORKERS=1 bin/rails test \
  test/operations/rp_step_up_callback_test.rb \
  test/integration/step_up_required_response_shape_test.rb \
  test/controllers/surface_sign_out_entry_and_birthdate_test.rb \
  test/controllers/base/org/identity \
  test/controllers/base/app/verifications_controller_test.rb \
  test/controllers/base/app/identity/credential_lists_test.rb \
  test/controllers/base/app/sign_outs_controller_test.rb \
  test/integration/base_app_step_up_classification_test.rb \
  test/integration/base_app_secret_index_test.rb \
  test/integration/inertia_page_contract_test.rb \
  test/integration/client_withdrawal_retired_routes_test.rb
```

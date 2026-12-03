# Base App session inventory Inertia verification

HEAD: `f5584d1eff0d723117353e2ea97db59dc0e215e8`. Verification included the uncommitted inventory
changes and the existing dirty worktree.

- AC-1 and AC-2: Rails integration tests checked the initial and Inertia representations, signed-out
  JSON refusal, JSON negotiation, no-store, and active sessions scoped to the account.
- AC-3 and AC-4: The same Rails run covered native form method override and CSRF, Step-Up
  navigation, single and bulk revocation, and current-browser logout response headers. The run
  included `base_preference_zenith_identity_test.rb`, `base_app_step_up_classification_test.rb`, and
  `sign_outs_controller_test.rb`. It passed 18 tests and 696 assertions with disposable Display
  Snapshot keys scoped to the test process. A broader run failed the previously observed
  credential-metadata Step-Up test with HTTP 401. That test was excluded from the focused rerun.
- AC-3: The inventory, migrated screens and Inertia entrypoint Vitest files passed 27 tests. The new
  inventory checks covered fetch isolation, native forms, empty inventory, request rejection and
  refusal of cross-origin actions.
- Changed-file RuboCop and Oxlint passed. The repository-wide frontend check stopped on existing
  unrelated lint errors. The actual browser's processing of `Clear-Site-Data` was not exercised.

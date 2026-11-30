# Cockpit Step-Up regression verification

Base HEAD `996b8e5821e072effe8b93e82d27e981cd440727`. The checkout already included unrelated Rails
and frontend work. Only the RP callback test and this evidence are included here.

- Org IAM grant/revoke returned 503 because the test did not provision the compliance retention
  policy needed for its Chronicle intent.
- Org Support session revocation returned 503 for the same missing Chronicle prerequisite. The
  operator capability ADR requires an intent before either mutation and specifies 365-day compliance
  retention. Both tests now provision the actual policy as other Org tests do.
- App cancellation still returns to the protected birthdate page without installing evidence. Its
  next request correctly challenges with the declared `settings_birthdate` scope. The old assertion
  omitted that parameter. The Org expectation still asserts its existing URL.

The three failures reproduced with `bin/rails test test/operations/rp_step_up_callback_test.rb`
filtered to Org IAM grants, Org Support revocation, and App HTTP cancellation. After the fixes,
filtering to both Org mutations and both App and Org HTTP cancellation yielded 4 runs, 56
assertions, and no failures or errors. Focused RuboCop and the diff whitespace check passed.

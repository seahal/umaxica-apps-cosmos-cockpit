# Base logout return session cookie

Governance HEAD `45201e1d61fd25df2291f780adc4db9481e9c34c` and Access HEAD
`1aac8a5d808f7bdd34c4290f90224dc486615051` ran in development worktrees with unrelated edits. The
launcher and Jump integration test matched the Governance commit.

The new App and Org tests first reproduced a Rails session Set-Cookie on the signed Jump `303`. With
session persistence suppressed for the logout Jump hop, both realms still verified the signed Jump
return, redirected to the exact token-free URI and refused an invalid Jump token. Neither response
wrote the Rails session cookie.

`direnv exec . env RAILS_ENV=test PARALLEL_WORKERS=1 bin/rails test test/integration/jump_rt_return_verification_test.rb test/integration/base_visa_logout_return_test.rb test/integration/base_visa_browser_status_deadline_test.rb`:
24 runs, 190 assertions, no failures, errors or skips. Targeted RuboCop passed both changed files.

Chromium used the usual Org dashboard logout form with a disposable development passkey. Cancel
returned to the dashboard with the original RP session and HTTP `200`. Stop returned HTTP `200` at
the completion page and a fresh dashboard request redirected to sign-in. Neither the initial Jump
`303` nor the canonical completion wrote the Rails session cookie on either decision. The
intermittent completion `404` did not recur in this repeat. Its cause remains unproven. Firefox's
initial Visa logout refusal remains deferred.

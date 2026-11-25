# Governance CI after Base sign-flow fixes

Ran `direnv exec . env RAILS_ENV=test bin/ci` at
`0ed7c369867795183eb026e940f4ca7644c37a2e` with unrelated worktree changes,
using the Governance test environment. The command exited 1.

Rails ran 7,914 tests and 53,493 assertions, with 23 failures, 15 errors,
and zero skips. Compared with the earlier working-tree run at
`fb91562e0f4b2e3372484c600f3dd55b8b9ab417`, 38 failing test names recurred,
14 cleared and none appeared for the first time. This is a comparison of
working-tree runs.

Database setup, Rails boot, repository knowledge, ERB lint and the
authentication invariant gate passed. The invariant gate ran 18 tests and 47
assertions. JavaScript style and tests, Ruby style (48 offenses), the Gem
audit and Brakeman failed. This run does not establish browser acceptance or
staging conformance.

## Base entry and session follow-up

At Governance `42c94f325` with unrelated working-tree edits, login
exchange, login finalization, Visa client, session deadline and revocation
order tests passed 44 tests and 675 assertions against the test databases.

A separate run of `rp_selector_flow_test.rb`,
`base_shared_rp_cell_selection_test.rb` and `neutral_rp_entry_contract_test.rb`
ran 16 tests and 59 assertions with four failures and three errors. The
selector cases attempted unstubbed discovery. The neutral-entry cases
disagreed with the route inventory and the assumed authenticated session
fixture. The shared-cell cases expected step-up 503 and observed 409.
These observations come from the current working tree and are not a
clean-branch baseline.

## Full CI after the selector fixture correction

`direnv exec . env RAILS_ENV=test bin/ci` at `4c18ab0d5` exited 1.
The working tree included unrelated edits. Rails ran 7,919 tests and
53,555 assertions with 22 failures, nine errors and zero skips. The
authentication invariants passed 18 tests and 47 assertions. Compared
with `0ed7c3698`, 30 failing names recurred, eight cleared (including
the two previously failing RP selector cases), and one appeared: the App
step-up authorization endpoint unavailable case. This is a comparison
of working-tree runs, not a clean-branch attribution. JavaScript style
and tests, Ruby style (48 offenses), Gem audit and Brakeman also failed.

The newly failing step-up case passed in isolation at `c0f86c2d4` (one
test, four assertions). The full run attempted PAR while the case only
stubbed Discovery failure. A previously populated Discovery cache is
consistent with the difference. The ordering and cache state that caused
the full-run result have not been reproduced. The step-up test and
implementation already contain separate uncommitted work.

The Org isolation fixture had an authenticated advanced operator and no
registered passkeys. Its GET to the Org sign entry returned 503, consistent
with D-132: that controller is outside the second-passkey gate's allowlist.
The protected verification GET is allowlisted and returned 200 for the
same session before App refused the Org session reference. Anonymous
development GETs to both Base sign entries returned 200. These checks
do not verify the second-passkey enrollment handoff.

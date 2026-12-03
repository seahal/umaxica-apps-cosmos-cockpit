# Base App and Org refresh regression checks

Governance HEAD was `c734c7adb6d8b6f1430a87ca301d13f0fbac43e2`. Tests ran in the development
worktree with unrelated local edits against the local test database on 2026-11-21 JST.

`PARALLEL_WORKERS=1 bin/rails test test/integration/base_visa_browser_status_deadline_test.rb test/integration/base_visa_status_revocation_order_test.rb`
passed with 26 tests and 372 assertions. Both realms use the shared refresh operation. These tests
exercised the protected-request deadline and revocation ordering, including a stop winning over a
concurrent positive result. Visa responses at this boundary are test doubles. This run does not
establish live Org refresh, confirmed sign-out, or conformance.

## Sign-flow regression follow-up

Governance HEAD was `73a973d4a093374b8bd973c8159cc4f9b76add54`. The run used the
local test databases and the current worktree, which contained unrelated edits.

```sh
PARALLEL_WORKERS=1 direnv exec . bin/rails test \
  test/integration/{base_fapi_browser_entry,base_fapi_rate_limit,base_visa_logout_return,base_visa_browser_status_deadline,base_visa_status_revocation_order,rp_backchannel_logout_receiver}_test.rb \
  test/operations/{base_fapi_login_start_operation,base_fapi_login_exchange_operation,base_fapi_login_finalizer,client_registration_start_committer}_test.rb \
  test/adapters/base_fapi_visa_client_test.rb
```

The run passed with 73 tests, 1,038 assertions and zero failures, errors or skips.
This covers selected Base registration, callback, refresh and logout behavior at the
Governance boundary. Live browser acceptance and staging conformance remain open.

## Discovery and token endpoint contract

At Governance `83971a8ee8f389f47f299f5783199b9dce614d27`, the local test database
run passed 35 tests and 521 assertions, with no failures, errors or skips.
The worktree contained unrelated edits, including the Visa client adapter.

```sh
direnv exec . bin/rails test test/services/oidc/acme_service_origin_test.rb \
  test/adapters/base_fapi_visa_client_test.rb \
  test/integration/base_visa_browser_status_deadline_test.rb
```

The checks cover bounded Discovery caching, invalid issuer and off-origin
endpoint refusal, fresh DPoP at refresh, malformed refresh reply handling,
and existing-session deadlines during outages. Visa boundary responses in
these tests are controlled fixtures; live cross-repository acceptance remains open.

## Governance whole-repository CI

At Governance `fb91562e0f4b2e3372484c600f3dd55b8b9ab417`,
`RAILS_ENV=test direnv exec . bin/ci` used the local test databases and a worktree
with unrelated changes. Both database setup steps passed, and the previously
recorded Zenith schema stop did not prevent this run from reaching Rails tests.

The command exited 1. Rails ran 7,903 tests and 53,311 assertions with 30 failures,
22 errors and no skips. Authentication invariants passed all 18 tests and 47
assertions. Repository knowledge, ERB and Rails boot passed. Ruby and JavaScript
style, JavaScript tests, Brakeman and the gem audit failed. The gem audit reported
Puma advisory GHSA-xw3h-pgr9-3vg7. A clean baseline with the same dependencies
was not run, so the remaining Rails failures cannot all be attributed to a
particular change.

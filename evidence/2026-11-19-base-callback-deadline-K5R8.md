# Base App and Org callback deadline at session commit

Date: 2026-11-19 JST. Governance base HEAD: `79373a3ea`. Tests ran in the local worktree.

```sh
direnv exec . bin/rails test \
  test/operations/{base_fapi_login_exchange_operation,base_fapi_login_finalizer,rp_callback_committer,rp_cell_session_revoker}_test.rb \
  test/integration/base_fapi_browser_entry_test.rb \
  test/concurrency/rp_callback_jti_replay_test.rb
```

28 tests, 233 assertions, zero failures, errors or skips.

- A pending callback that matches its state and browser but is already past its deadline closes the
  attempt as expired without contacting the token endpoint. Insufficient time before the deadline
  closes it as failed without contacting the token endpoint.
- The finalizer propagates the locked attempt's exact deadline into session commit. Tests for both
  realms advance the test database clock at the session-lock boundary to the exact deadline. The
  inner commit rolls back without retaining an ID token JTI receipt or an RP session, and the
  attempt is saved as expired.
- Session commit, revocation, signed callback and concurrent JTI replay regressions passed.

The late-clock cases simulate the time spent obtaining a lock; they are not a production lock
latency measurement. Real browser completion was not exercised in this run.

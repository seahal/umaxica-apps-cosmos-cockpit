# Repeating a completed Base App callback

Date: 2026-11-19 JST. Governance base HEAD: `50550ba72`.

```sh
direnv exec . bin/rails test \
  test/adapters/base_fapi_visa_client_test.rb \
  test/operations/base_fapi_login_{exchange_operation,finalizer}_test.rb \
  test/integration/base_fapi_browser_entry_test.rb \
  test/operations/rp_cell_session_revoker_test.rb
```

24 tests, 238 assertions, zero failures, errors or skips.

The test invokes the callback operation after request authentication has provided a session ID. Only
the exact session associated with the completed attempt receives the already-completed outcome, and
only while both session and OP binding are live at the time of the database query. Missing cookies
(no eligible session ID), a different session for the same subject, an expired session, a revoked
session and a revoked OP binding all yield interruption. No duplicate request contacts Visa or
changes the completed attempt.

The existing Visa client wraps the token post and its one DPoP nonce retry in one five-second
timeout. The signed nonce-retry test passed, but elapsed time under a real network delay was not
measured here. Org completion replay still needs its immutable attempt-to-session association. The
browser and deployed services were not exercised in this run.

# Base App FAPI callback verification

Governance commit `5fb1b69da`.

The callback request test now exercises the real exchange operation, ID token verifier, and
session finalizer. With a mismatched issuer, the request reaches neither token redemption nor
session creation and the pending attempt is preserved. With the expected issuer, the callback
uses the saved verifier and DPoP sender, validates a fixture-signed PS256 ID token, and
commits a Base session bound to that token's subject and sid. State and code are absent from
the redirect. The test substitutes the Visa HTTP response and key lookup.

Command: `bin/rails test test/integration/base_fapi_browser_entry_test.rb test/operations/base_fapi_login_finalizer_test.rb test/operations/base_fapi_login_exchange_operation_test.rb`.
Result: 12 tests, 124 assertions, no failures, errors or skips.

The legacy front-channel callback suite remains tracked separately. Live SES delivery,
browser enrollment and Base session completion across both services remain pending.

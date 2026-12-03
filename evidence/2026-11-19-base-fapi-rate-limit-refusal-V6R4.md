# Base App and Org login rate-limit refusal

Date: 2026-11-19 JST. Governance base HEAD: `daee43cec`. The commands ran in the local worktree.

```sh
direnv exec . bin/rails test \
  test/integration/base_fapi_rate_limit_test.rb \
  test/integration/base_fapi_browser_entry_test.rb \
  test/integration/base_app_email_h1_rate_limit_test.rb \
  test/controllers/concerns/rate_limit_test.rb \
  test/controllers/surface_default_web_rate_limit_test.rb
```

28 tests, 3363 assertions, zero failures, errors or skips.

- With an unavailable IP counter, both App and Org return 503 before invoking the login start or
  callback exchange operation. The response is non-cacheable and sets no cookie or redirect.
- The browser sign entry and POST still count once per request against the same existing surface/IP
  bucket. A counter at 301 still returns 429 and Retry-After 60.
- The regression suite exercises signed callback verification and session issuance with a test Visa
  response, the H1 refusal and the existing default surface limits.

The run does not exercise real browser completion or a deployed Valkey failover.

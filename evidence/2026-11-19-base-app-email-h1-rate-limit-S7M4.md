# Governance App email registration while Valkey is unavailable

Date: 2026-11-19 JST. Governance base HEAD: `02406a11d95a4100f511ab5b15b77dd7c1a09c08`.

```sh
direnv exec . bin/rails test \
  test/integration/base_app_email_h1{_ingress,_rate_limit}_test.rb \
  test/operations/client_registration_start_{committer,enforcement}_test.rb \
  test/controllers/concerns/rate_limit_test.rb
```

18 tests, 3264 assertions, zero failures, errors or skips.

- Without a working IP counter, H1 returns 503 before inspecting the envelope.
- With a valid H1 payload and an unavailable identifier counter, H1 returns 503 before using the
  receipt or creating a registration or account. The request fixtures isolate the counter behavior
  by supplying decrypted claims through a test verifier.
- Exceeding the existing identifier window with a working counter returns 429 and Retry-After.
- Refusals are non-cacheable and do not set a registration cookie or return a redirect. Diagnostic
  details from the counter exception do not reach the response.
- The existing commit and enforcement tests still pass.

This is a local HTTP integration check. Real App signup through the deployment tunnel and the
browser return to sign-in are outside this run.

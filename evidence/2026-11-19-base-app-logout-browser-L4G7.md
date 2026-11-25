# Base App logout browser verification

- Access HEAD `b2c54d0b4`
- Governance HEAD `077adb859`
- Development environment using Chromium and a disposable WebAuthn virtual authenticator. Only the
  public credential was registered with Governance. The browser exercised the standard application
  routes, including the explicit confirmation on Visa.

| Stage                    | Result                                                                                                                                                       |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Base sign-in             | Callback returned 303 and the authenticated dashboard returned 200.                                                                                          |
| Base logout confirmation | Existing `/sign/out/new` reached `/sign/out/edit`, which returned 200. Confirmation POST returned 303 toward Visa.                                           |
| Visa logout confirmation | `POST /oidc/logout/confirmation` returned 303.                                                                                                               |
| Base logout completion   | Jump return to `/sign/out/completion` returned 303 to the clean URL. The clean URL returned 200 with `Clear-Site-Data` directives for `cache` and `storage`. |
| Session after logout     | RP session Cookie absent. Back navigation did not restore the authenticated dashboard. A fresh `/dashboard` request redirected to `/sign`.                   |

Before `077adb859`, the browser lost its RP session as expected, but the completion callback
returned 400. The Jump verifier rejected the Visa source. The policy now accepts a signed return
only from the matching Visa realm and only at the existing completion path.

Tests run with `bin/rails test` in the respective repositories:

- Access: `test/integration/oidc_current_device_logout_test.rb`,
  `test/integration/oidc_logout_realm_acceptance_test.rb`,
  `test/integration/routes/sign_out_oneshot_contract_test.rb`. 60 tests, 763 assertions.
- Governance: `test/services/jump_rt/return_policy_test.rb`,
  `test/integration/jump_rt_return_verification_test.rb`,
  `test/controllers/base/app/sign_outs_controller_test.rb`. 29 tests, 142 assertions.
- Governance: `test/controllers/base/app/sign_outs_controller_test.rb` and
  `test/integration/rp_backchannel_logout_receiver_test.rb`. 11 tests, 102 assertions.

All listed runs passed. The browser run covered Base App. Org's matching-realm Jump policy and
cross-realm refusals were covered by Rails tests.

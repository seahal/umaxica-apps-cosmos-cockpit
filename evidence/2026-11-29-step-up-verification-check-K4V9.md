# Step-up verification check and blocker diagnosis (App surface)

## Revisions

- Governance (`umaxica-apps-cosmos-cockpit`) HEAD: `0ba421dae9c60a5dceb0a88b067ee726deac654d`
- Access (`umaxica-apps-cosmos-access`) HEAD: `998c197770e28b214a4405704d991c24cad51477`
- Both working trees had uncommitted changes that affected these results.

## 1. Access tests and RuboCop for `OpGrantRootBindingService` changes

- Command (`umaxica-apps-cosmos-access`):
  `direnv exec . bin/rubocop app/services/op_grant_root_binding_service.rb app/services/base_step_up_session_binding.rb app/services/base_step_up_email.rb app/controllers/visa/app/api/v0/sensitive_admissions_controller.rb app/controllers/visa/app/api/v0/sensitive_admission_sessions_controller.rb app/controllers/visa/org/api/v0/sensitive_admissions_controller.rb app/controllers/visa/org/api/v0/sensitive_admission_sessions_controller.rb test/controllers/auth/step_up_codes_test.rb`
  - Result: **PASS** (`8 files inspected, no offenses detected`).
- Command (`umaxica-apps-cosmos-access`):
  `direnv exec . bin/rails test test/controllers/auth/step_up_codes_test.rb test/controllers/auth/step_up_passkeys_test.rb test/controllers/visa/op_dependent_endpoints_unavailable_test.rb`
  - Result: `8 runs, 175 assertions, 1 failures, 0 errors, 0 skips`.
  - `test/controllers/auth/step_up_codes_test.rb`: **PASS**.
  - `test/controllers/auth/step_up_passkeys_test.rb`: **PASS**.
  - `test/controllers/visa/op_dependent_endpoints_unavailable_test.rb`:
    - `App and Org sensitive APIs accept one root rotation and refuse a different family`: **PASS**.
    - `UserInfo returns only the authenticated subject for active App and Org grants` (line 12):
      **FAIL** (`Expected 200, got 401 {"error":"invalid_token"}`).
      `OidcOpEndpoint#active_userinfo_grant?` does not call `OpGrantRootBindingService`, so this
      failure is separate from the grant-binding fix.

## 2. Live browser passkey investigation and Access fix

### Root cause found: 10-second `__Host-auth_sid` cookie expiry after step-up handoff

- Initial live browser check on `https://www.umaxica.app/identity/birthdate?ri=jp` -> Base
  `/verification` -> Visa -> `https://auth.umaxica.app/verification`:
  - Clicking `#begin-passkey` returned `400 Bad Request` (`text/plain`:
    `パスキーを確認できませんでした。`).
  - Access log showed `ClientAuthCeremonySession` lookup with `sid_digest = e3b0c442...` (SHA-256 of
    empty string), ~12 seconds after `GET /verification` had succeeded.
  - The preceding `INSERT INTO "client_auth_ceremony_sessions"` recorded `expires_at` only ~8.98
    seconds after `created_at` (`06:13:49.806` -> `06:13:58.788`).
- Cause: `BaseFapiAuthAdmission#redeem_step_up_admission!`
  (`app/controllers/concerns/base_fapi_auth_admission.rb:230`) set the admitted ceremony session and
  `__Host-auth_sid` cookie expiry to
  `[locked.expires_at, now + AuthCeremonySession::DEFAULT_TTL].min`, where `locked.expires_at` is
  the ~10-second handoff transport TTL rather than the ceremony lifetime.
- Fix applied (uncommitted, in `umaxica-apps-cosmos-access`):
  - Changed line 230 to
    `[parent.expires_at, locked.curfew_at, now + AuthCeremonySession::DEFAULT_TTL].min`.
  - Verified with `direnv exec . bin/rubocop app/controllers/concerns/base_fapi_auth_admission.rb`
    (**PASS**, 0 offenses) and
    `direnv exec . bin/rails test test/controllers/auth/step_up_codes_test.rb test/controllers/auth/step_up_passkeys_test.rb`
    (**PASS**, `5 runs, 90 assertions, 0 failures`).

### Live browser re-test after fix

- Flow: `https://www.umaxica.app/identity/birthdate?ri=jp` ->
  `https://www.umaxica.app/verification?return_target=%2Fidentity%2Fbirthdate&ri=jp` -> `続行` ->
  `https://auth.umaxica.app/verification` -> click `#begin-passkey`.
- Observed:
  - `POST https://auth.umaxica.app/verification/passkey/options`: **HTTP 200** (`application/json`).
  - Non-secret options fields: `rpId = "auth.umaxica.app"`, `userVerification = "required"`,
    `allowCredentials = []`, `timeout = 120000`.
  - Console errors/warnings: none.
  - `#passkey-status`: `"パスキーを確認しています"`; Chrome native WebAuthn dialog opened and waited
    for user approval.
  - Server config check
    (`Webauthn::RelyingPartyConfigResolver.resolve(Webauthn::Surface.for(:app))`):
    `rp_id == "auth.umaxica.app"` (`true`), `origin == "https://auth.umaxica.app"` (`true`).
- Stopped before completing the native passkey prompt per user instruction.

### Additional live browser observations on `auth.umaxica.app/verification`

- `Auth::App::StepUpPasskeysController` applies `rate_limit to: 5, within: 1.minute` across all
  actions (`show`, `email`, `totp`, `options`, `create`, `cancel`), which triggered HTTP `429`
  during normal navigation between methods within one minute.
- Links to `/verification/email` and `/verification/totp` were rendered even when the test client
  had neither method registered; clicking them returned HTTP `403`.
- `step_up_passkey.html.erb` uses `data-webauthn-submit="form"` (`transport.js`), requiring a second
  click on `#submit-assertion` after the WebAuthn prompt succeeds (no auto-submit).

## 3. Blocker 1: Email OTP delivery (`step_up_email_deliver` -> HTTP 500 -> Access 422)

- Inspected environment variable names (values masked) of the running Governance Puma master on port
  `3020` (PID `3979454`): none of `GOVERNANCE_DEVELOPMENT_STEP_UP_SMTP*` are present.
- Inspected `direnv exec . env` key names in `umaxica-apps-cosmos-cockpit`: all five keys
  (`GOVERNANCE_DEVELOPMENT_STEP_UP_SMTP`, `_HOST`, `_FROM`, `_USERNAME`, `_PASSWORD`) are present.
- Unhandled 500 cause: `ClientAuthenticationProofCommitter.deliver_step_up_email!`
  (`app/operations/client_authentication_proof_committer.rb:102`) calls `deliver_now` without
  rescuing `Net::SMTPError`, `Timeout::Error`, `SocketError`, or `IOError`, and
  `ClientAuthenticationProofsController#create` does not rescue them.
- Smallest proposed fix: rescue mail transport errors, log a redacted error event (`error_class`
  only), and return HTTP `503` (`{ error: "temporarily_unavailable" }`).
- Skipped Email OTP and TOTP verification per user instruction.

## 4. Per-page and per-method summary

| Target                             | Status                      | Notes                                                                                                                                                |
| :--------------------------------- | :-------------------------- | :--------------------------------------------------------------------------------------------------------------------------------------------------- |
| `/identity/birthdate`              | not verified (partial pass) | Redirect to `/verification`, Visa handoff, and `POST /verification/passkey/options` 200 verified; stopped at native WebAuthn prompt per user request |
| `/identity/passkey_enrollment/new` | not verified                | Stopped at user request before completing passkey assertion                                                                                          |
| `/identity/passkeys/:id`, `/edit`  | not verified                | Same as above                                                                                                                                        |
| `/identity/social/google`, `/edit` | not verified                | Same as above                                                                                                                                        |
| `/identity/totps/:id`              | not verified                | Skipped per user request                                                                                                                             |
| `/identity/emails/:id/edit`        | not verified                | Skipped per user request                                                                                                                             |
| Passkey                            | partial pass                | Options 200 + WebAuthn prompt verified after fixing 10s `auth_sid` expiry bug; assertion submission not completed per user request                   |
| Email OTP                          | not verified                | Skipped per user request; Puma env mismatch and unhandled 500 root-caused                                                                            |
| TOTP                               | not verified                | Skipped per user request                                                                                                                             |

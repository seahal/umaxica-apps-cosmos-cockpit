# Base demand-driven refresh verification

2026-11-21. Governance sign-flow cleanup B1. Access prerequisites were tested before editing
Governance against Access revision `8098417d6`.

- The existing Access code redemption, token exchange and root-stop HTTP tests used the registered
  `base-app-ww` and `base-org-ww` client profiles and local SQL fixtures. They passed 64 tests and
  589 assertions. This checked code-grant issuance, stable OAuth refresh tokens, DPoP verification
  and root-stop `invalid_grant` under both realms.
- Governance tests for the Visa client, Base login, browser and API authorization, timeout
  boundaries, revocation ordering and logout return passed 56 tests and 873 assertions.
- The browser request integration cases pass before the deadline without contacting Visa. At the
  deadline, an authenticated DPoP refresh uses the existing lease and updates the same session only
  within its authority. A missing credential, outage, stale response or failed lease adds no time. A
  stopped session cannot be restored by a late successful refresh. A different session for the same
  subject survives `invalid_grant` on the checked session.
- The local caps use the current Base absolute session expiry and stored refresh expiry. Visa checks
  its own root idle limit and bounds its reported access lifetime accordingly.
- Base continues to use Visa's session status route for logout outcomes. The resulting browser or
  API request never receives the refreshed Visa Access Token or Refresh Token.
- No live deployment or end-to-end authenticated Chromium refresh was exercised. B4 tracks browser
  confirmation, cancellation and completion through Visa.

## Base App follow-up

Governance `144a7585555eaeae9410c65e925c713609ccc910` already includes `dc64761ba`. Access was at
`ceea50c9caf1d5794e00411e0b816c71e822f26e`. Checks ran against local working trees with unrelated
changes, including uncommitted edits in the Governance logout return test file. This follow-up
changes only this evidence record and exercises App cases. The existing shared implementation also
handles Org.

Protected Base App browser and API requests use the existing deadline. A request before it uses the
local session. A request at or after it needs a successful OAuth refresh. An `invalid_grant` result
ends the affected session and leaves the newer session intact. A Visa outage grants no extension,
and protected access is refused at and after the deadline. `session_status` remains the lookup for
logout outcomes.

- Governance ran 16 App cases with 264 assertions across
  `test/integration/base_visa_browser_status_deadline_test.rb`,
  `test/integration/base_visa_status_revocation_order_test.rb`,
  `test/integration/base_visa_logout_return_test.rb`, and
  `test/adapters/base_fapi_visa_client_test.rb` using `bin/rails test` with
  `-n '/test_app_|test_refresh_sends_the_app_/'`.
- Governance ran
  `bin/rails test test/controllers/base/app/api/v0/avatar/dashboard_identities_controller_test.rb`
  with 3 cases and 39 assertions.
- Access ran
  `bin/rails test test/controllers/visa/oauth_refresh_after_stop_test.rb -n '/test_client_/'` with 1
  case and 5 assertions. An authenticated App refresh after the Visa root stop returned
  `invalid_grant`.
- All runs had zero failures, errors, and skips. Governance RuboCop reported zero offenses on
  `BaseRpSessionRefreshOperation`, `BaseRpSessionAuthenticator`, and `BaseFapiVisaClient`.

The follow-up used automated integration and adapter tests. It did not execute a live browser
refresh or change deployment settings.

## Owner browser follow-up

The owner signed in to Base App with a passkey on 2026-11-21. The development working trees ran from
Governance `8725e7c3dd6370a138a0cd84690599e84dbfc7dd` and Access
`ceea50c9caf1d5794e00411e0b816c71e822f26e` and contained unrelated edits. This follow-up changes
only the evidence record. Timestamps below are Japan Standard Time.

- The sign-in callback returned 303 to the dashboard and the protected dashboard returned 200. Base
  held an encrypted refresh credential and its initial confirmation deadline was 05:51:45.
- Opening the dashboard in the same browser after that deadline triggered Visa App
  `POST /oauth/token` with a 200 response. Governance's refresh operation advanced the same stored
  session deadline to 05:57:47 and the protected dashboard returned 200. The application logs and
  database read showed a refresh of the existing session, with no second code callback.
- At 05:53:22, the owner-approved stop used the existing Visa authority-stop operation for the
  single root bound to this App session. The Visa root and its Base App grant were revoked.
  Governance acknowledged `POST /oidc/closures` with 200, recorded the SID tombstone, revoked the RP
  session, and removed the stored Refresh Token. The notification arrived before the renewed
  deadline, so this browser session could no longer reach the next exchange. Reopening the dashboard
  in the same browser returned 303 to `/sign`, which returned 200 and asked the owner to sign in.
  There was no additional token request or live `invalid_grant` response in this browser trial.
- The separate Access test
  `bin/rails test test/controllers/visa/oauth_refresh_after_stop_test.rb -n '/test_client_/'`
  confirmed the stopped Visa App root returned `invalid_grant` (1 test, 5 assertions). Governance
  `bin/rails test test/integration/base_visa_browser_status_deadline_test.rb -n '/test_app_handles_stop_/'`
  confirmed that this response ends access for the affected browser session (1 test, 15 assertions).
  Both checks passed.

# Step-up browser investigation (App surface)

## Revisions

- Governance (this repository) HEAD `0ba421dae9c60a5dceb0a88b067ee726deac654d`. The checkout was
  already dirty; uncommitted changes, including the new `lib/runtime_role.rb` entry for
  `base/app/sessions`, were loaded by the running server.
- Access (`umaxica-apps-cosmos-access`) HEAD `998c197770e28b214a4405704d991c24cad51477`. The
  checkout was already dirty. The grant-binding fix described below is uncommitted.
- Development host, browser: Chrome tab in a dedicated tab group, signed in to
  `https://www.umaxica.app` as one development client (device session 52).

## 1. `/sessions` raised `RuntimeRole::UnownedRoute`

- Observation: `GET /sessions?ri=jp` failed with `no runtime role owns base/app/sessions`.
- The working tree already listed `sessions` in `RuntimeRole::BASE_APP_RP_PATHS`;
  `ruby -e 'require "./lib/runtime_role"; p RuntimeRole.route_owner("base/app/sessions")'` returned
  `"rp-base-app-ww"`.
- Cause: `config/application.rb` loads `lib/runtime_role.rb` with `require_relative`, so the running
  Puma kept the old constant.
- Action: `kill -USR2` on the Governance Puma master (port 3020). Afterwards an unauthenticated
  `GET /sessions?ri=jp` returned `401` instead of the exception.
- `bin/rails test test/lib/runtime_role_route_ownership_test.rb` did not run: the shell lacked
  `PUBLIC_BASE_SERVICE_URL` (`KeyError` at boot). Not verified by test.

## 2. Step-up-protected App pages

Static inventory (GET pages under `base/app`):

| Page                               | Scope                                             | Browser result before `続行`                                                    |
| ---------------------------------- | ------------------------------------------------- | ------------------------------------------------------------------------------- |
| `/identity/birthdate`              | controller default                                | 303 to `/verification`                                                          |
| `/identity/passkey_enrollment/new` | `settings_passkey`                                | 303 to `/verification`                                                          |
| `/identity/passkeys/:id`, `/edit`  | `settings_passkey`                                | 303 to `/verification`                                                          |
| `/identity/social/google`, `/edit` | `settings_social_link` / `settings_social_unlink` | 303 to `/verification`                                                          |
| `/identity/secrets/new`, `/edit`   | `settings_secret_credential`                      | 503 before step-up (`unavailable_rp_root_feature`, intentional for RP sessions) |
| `/identity/totps/:id`, `/edit`     | `settings_totp`                                   | not reached: no TOTP registered                                                 |
| `/identity/emails/:id/edit`        | `settings_email`                                  | not reached: no email registered                                                |

Write-only step-up actions (PATCH/DELETE of the above, secret issuance/presentation, other-session
revocation, withdrawal) and the Org surface were not exercised.

## 3. Every step-up returned `login_required` (before the Access fix)

- Browser: `続行` on each of the six reachable pages ended at
  `/verification/oidc/callback?error=login_required`, page 「サインインし直してください」.
- Access log: each attempt reached `BasePushedAuthorizationConsumer#refuse_step_up!`.
- Access data at the time:
  - `ClientToken` 114 (family `675a…`, generation 0) and 116 (same family, generation 1).
  - `ClientDeviceSession` 52 `current_refresh_token_id = 116`.
  - `OpAppGrant` 79 `client_token_id = 114`, not revoked.
- Cause: Visa `/oauth/authorize` rotated the OP root (`RefreshTokenable.rotate_refresh!`) about ten
  minutes after sign-in. `OpAppGrant#client_token_id` is read-only, and `BaseStepUpSessionBinding`
  looked up the grant by the current root id, so the lookup returned nil. The same comparison
  existed in the four Visa sensitive-admission controllers.

## 4. Access fix (uncommitted, written by another agent)

- New `app/services/op_grant_root_binding_service.rb` (`OpGrantRootBindingService.matches?`):
  accepts a live grant when its issuance root shares the current root's `refresh_token_family_id`,
  has a generation no higher than the current root, and is either the current root or shares its
  `authentication_event_at`. Blank family refuses and logs
  `op.grant_binding.missing_refresh_token_family`. The agent found that full reauthentication keeps
  the family, hence the authentication-event comparison.
- Callers changed: `base_step_up_session_binding.rb`, `base_step_up_email.rb`, and the four
  `visa/{app,org}/api/v0/sensitive_admission{s,_sessions}_controller.rb`.
- Also modified: `test/controllers/auth/step_up_codes_test.rb`,
  `docs/mermaid/idp-state-machine-transition-inventory.md`,
  `specs/op-mediated-step-up/contracts/contract-draft.md`.
- Test and RuboCop results for that change were not observed in this session.

## 5. Step-up after the Access fix

- Browser flow now passes the binding: Visa `/oauth/authorize` 303 to Auth `/verification/handoff`,
  ceremony binding confirmation, then Auth `/verification` 200. By then the OP root had rotated
  again (current root 119; grant 79 still on 114).
- Passkey: `POST /verification/passkey/options` 200, then no assertion request reached the server.
  The browser-side outcome (cancelled dialog, no matching credential, or error) is unknown.
- Email OTP: `POST /verification/email/delivery` 422, then `/verification/email` and
  `/verification` 400.
  - Access `BaseStepUpEmail.deliver` calls Governance `step_up_email_deliver`; Access logged
    `auth.client_proof.refused` with `http_status: 500`.
  - Governance `POST /api/v0/client-authentication-proof` returned 500 with
    `Net::SMTPFatalError (550 5.7.1 Email sending is not enabled for domain umaxica.app)`.
  - The running Governance Puma master environment did not contain
    `GOVERNANCE_DEVELOPMENT_STEP_UP_SMTP`, although the local environment file sets it. Inference:
    the process was started before that setting existed, so the step-up override sender
    (`email.umaxica.app`, see `2026-11-29-development-step-up-sender-P4R8.md`) was not used. Not
    verified by restarting with the setting.
  - A delivery failure surfaces as HTTP 500 from the client-authentication-proof endpoint rather
    than an explicit refusal.

## 6. Fresh sign-in and method availability

- After sign-out and a fresh sign-in, `続行` on `/identity/birthdate` reached Auth `/verification`
  without `login_required`. Auth offered only 「パスキーで再認証」; cancelling (`キャンセル`, then
  `やめる`) returned to the Governance step-up page.
- Access `BaseStepUpAuthorization#allowed_methods` intersects `BaseStepUpMethodPolicy` (App normal:
  passkey, email OTP, TOTP; App advanced: passkey) with Governance `step_up_account_status`
  `available_methods`. The test account has one passkey and no TOTP or email, so only passkey is
  offered.
- `/identity/first_enrollments/totp/admission/new` returned 403: `StepUpBootstrapEligibilityQuery`
  allows first-method enrollment only when the actor has no passkey, TOTP, verified email or
  completed first enrollment. An account whose only method is an unusable passkey cannot complete
  step up or add another method through this path.

## 7. Automated step-up tests (same revisions, dirty checkouts)

- Governance: 52 step-up-related test files (controllers under `base/app`, step-up integration,
  operations, resolvers, services, models, jobs). 351 runs, 6 failures, 25 errors.
  - 14 `Base::App::RootsControllerTest`, 1 `SelectorControllerTest`, 2
    `AppWithdrawalStepUpEnforcerTest`, 1 `StepUpRequiredResponseShapeTest`: undefined route helpers
    (`base_app_root_url`, `base_app_root_path`, `base_app_identity_withdrawal_url`); the working
    tree has uncommitted `config/routes/base.rb` changes.
  - 2 `StepUpRequiredResponseShapeTest`: `StrictLoadingViolationError` on
    `RpBase{App,Org}Session#op_session_binding`.
  - 6 `StepUpAuditDeliveryJobTest`: missing `ChronicleRetentionPolicy`.
  - 2 `RpStepUpCallbackTest` (Org IAM grant, Org support session revocation after step-up): 503
    instead of 303.
  - 1 `BaseStepUpIntentAuthorityTest`: unstubbed Visa PAR request.
  - 1 `ClientAuthenticationProofsControllerTest` (Secret proof expected `not_active`, got
    `verified`); 1 `RpRootFeatureRefusalTest` (expected JSON, got text).
- Access: 54 step-up-related test files. 337 runs, 1 failure, 7 errors.
  - 7 errors: missing `ChronicleRetentionPolicy` (`StepUpAuditDeliveryJobTest`,
    `SensitiveAdmissionAuditDeliveryTest`).
  - 1 failure: `VisaOauthPushedAuthorizationRequestsControllerTest` passkey callback test returned
    422 「メールアドレスまたは電話番号を入力してください。」.
  - The added rotation tests
    (`App step-up redeems a code with the original grant after N root refresh rotations`,
    `App email step-up after root refresh rotation ...`) passed.
- Whether each failure predates the uncommitted work was not determined.

## 8. First end-to-end success (email OTP, App)

- Governance `bin/dev` was restarted through `direnv exec . bin/dev` before this run.
- A different development client signed in by email (normal mode, one effective `ClientEmail` with
  status `VERIFIED`, no passkey, no TOTP, no external identity).
- `/identity/birthdate` → `/verification` → `続行` → Auth `/verification` offered only
  「メールコードを使う」.
- `コードを送る`: Governance `POST /api/v0/client-authentication-proof` 200, Access
  `POST /verification/email/delivery` 200, no SMTP error in the Governance log.
- The user entered the delivered code. Access `POST /verification/email` 303, Visa
  `/verification/completion` 200 then `POST` 303, Governance `/verification/oidc/callback` 303,
  `/identity/birthdate` 200. The page showed the birthdate.
- Within the following minute, with no further prompt, these returned 200: `/identity/social/google`
  (「現在、アカウントを連携できません」), `/identity/passkey/enrollment/new` (page with a `続行`
  form; not submitted), `/identity/emails/:id/edit` (delivery preferences), `/identity/sessions`.
  The routes had changed in the working tree: `/identity/passkey_enrollment/new` now returns a
  routing error, and passkey addition lives at `/identity/passkey/enrollment/new`.
- Cause of no re-prompt: for a local RP session `require_local_rp_step_up!` accepts any present
  `current_step_up_evidence`, ignoring scope, valid for `StepUpEvidenceValue::MAX_AGE_SECONDS`
  (300). This matches accepted `specs/base-app-passkey-addition/spec.md` AC-12 (session-wide,
  unconsumed evidence; no scope binding).
- About 5.5 minutes after the step-up (11:57 UTC), `/identity/birthdate` and
  `/identity/emails/:id/edit` again redirected to the Governance step-up page, so the 300-second
  expiry is enforced.

## Unrelated failures seen during the run

- Both applications repeatedly fail `StepUpAuditDeliveryJob`, `ContactAuditDeliveryJob` and
  `PasskeyAuditDeliveryJob` with `ActiveRecord::RecordNotFound` for `ChronicleRetentionPolicy`.

## Not verified

- Successful completion of any step-up method end to end.
- TOTP and email-scope step-up pages (no test data).
- Org surface step-up.
- `refresh_token_family_id` is nullable in the Access schema; no data-shape change was made.

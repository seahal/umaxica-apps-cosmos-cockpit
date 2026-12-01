# Restore Base App identity registration flows after the Cosmos split

Status: ready for implementation (Codex). Date: 2026-12-01.

## Context

Step-up for Base App identity screens now works: the access log shows
`/identity/{telephones,secrets,social/*}` redirecting to `/verification` with 303 and returning 200
afterwards. The registration flows that existed before the split (reference commit `eedf4f51e^`)
were replaced with "unavailable" stubs. Restore them on top of the current step-up and controller
design. Do not resurrect the pre-split structure verbatim.

Read before editing (see `AGENTS.md` task rule index): `generic/rails-change-discipline.mdc`,
`generic/controllers.mdc`, `project/controller-inheritance.mdc`, `generic/routing.mdc`,
`project/surfaces.mdc`, `generic/authentication-boundaries.mdc`,
`generic/no-compatibility-layer.mdc`, `generic/fail-fast.mdc`, `generic/no-flash-messages.mdc`,
`docs/architecture/i18n.md`, `docs/reference/react.md`, `DESIGN.md`, `generic/testing.mdc`. Work
items 2 and 3 touch credentials: also load `generic/absolute-rules.mdc` and
`project/regression-guards.mdc`.

Common constraints:

- Keep the current step-up form: `step_up ..., at: :action` plus
  `return if require_declared_step_up! == false` in each action. Do not reintroduce old scope names
  (`settings_secret_credential`) alongside new ones.
- Keep `authorize!` before any state change. Keep existing rate limits; port the pre-split ones.
- Do not log numbers, OTPs, secrets or signed references.
- Use the order below; each item is an independent commit with its own tests.

## 1. Secret registration — `/identity/secrets` (smallest)

Observed: `before_action :render_unavailable_secret_management` returns 503 for every
`RpBaseAppSession`, so `new/create/edit/update/destroy` never run
(`app/controllers/base/app/secrets_controller.rb:118`). The action bodies, issuers and committers
are already present.

Do:

- Remove the unavailable guard and the `add_unavailable_message` / `notice` props once the flow
  works; show the add link on the index.
- Decide the step-up scope per action (pre-split: `settings_secret_credential` for mutations;
  current: `settings_secret_view` for all). Check the scope registry/ADR and use the one it defines
  for mutation; do not keep both.
- Compare with `git show eedf4f51e^:app/controllers/base/app/secrets_controller.rb` and the
  `SignSettingsSecretCredential*` concerns at that commit (cache control, Turnstile guard) and port
  what is still required: `Cache-Control: no-store` on pages that present a secret is mandatory.

Done when: a signed-in user after step-up can create, rename and revoke a secret; capacity full,
invalid name, rate limit (5/min: 5th allowed, 6th rejected) and missing step-up paths are tested.

## 2. Session sign-out confirmation — `/identity/sessions`

Observed: `DELETE /sessions/:ref/sign_out` executes immediately (303) after step-up; no
confirmation. Pre-split props carried `confirm:` (`base.app.identity.sessions.index.revoke_confirm`,
`sign.app.settings.sessions.revoke.others_confirm`).

Do:

- Add a confirmation step in `src/pages/base/app/identity/sessions/index.tsx` before submitting
  either the single sign-out or the "sign out other sessions" form. Use an accessible dialog
  consistent with `DESIGN.md`, not `window.confirm`, unless the design guidance says otherwise.
- Pass confirmation texts via `inventory_page_props` with explicit translation keys under
  `base.app.identity.*` (ja and en). Do not reuse the old `sign.app.*` keys.
- Sign-out URLs must stay out of Inertia props and history (they are fetched by
  `session_inventory`).
- Server behavior is unchanged: step-up still required on `destroy`/`destroy_one`.

Done when: cancel sends no request; confirm sends the DELETE; component tests (Vitest) and the
existing controller tests pass.

## 3. Telephone registration — `/identity/telephones`

Observed: `new/create/edit/update/destroy` all call `unavailable_telephone_operation`
(`app/controllers/base/app/identity/telephones_controller.rb:44`). Pre-split:
`git show eedf4f51e^:app/controllers/base/app/identity/telephones/registrations_controller.rb`
(Turnstile stealth check, `enforcement_blocks_telephone_attachment?`,
`initiate_telephone_verification` via `VerificationClient`, SMS OTP, session-scoped registration
key, OTP response timing, rate limit 5/60s).

Do:

- First confirm ownership: `AGENTS.md` says Access owns credential ceremonies. If the telephone OTP
  ceremony belongs to Access now, stop and report instead of porting it into Cockpit. If it stays in
  Cockpit, continue.
- Restore a registration controller under `Base::App::Identity::Telephones` with routes
  `resource :registration, only: %i(new create edit update)` inside `namespace :telephones`, and
  point the index add link at it. Step-up scope `settings_telephone`.
- Verify each included concern still exists (`VerificationClient` and `CloudflareTurnstile` do;
  `EnforcementIdentifierGate`, `EmailOtpResponseTiming`, `CommonRedirect` must be checked). Missing
  ones are ported in the smallest form needed, not as compatibility shims.
- Respect `outbound_sms_suspended` (FeatureFlags); fail visibly when suspended.
- Implement `destroy` (unlink) with step-up and ownership check; keep `edit/update` unavailable only
  if there is no defined behavior for them, and say so in the PR.
- Investigate the one `401` observed on `GET /identity/telephones` right after returning from
  step-up.

Done when: add number → OTP → verified `ClientTelephone`; tests cover wrong OTP, expired
registration session, blocked identifier, Turnstile failure, SMS suspended, rate limit boundaries
(4/5/6), and no step-up.

## Out of scope

Google / Apple linking (`/identity/social/*`): Cockpit already has the start/preparation/completion
handoff and gates it with Flipper `base_app_google_link_available` / `base_app_apple_link_available`
(fail-closed). The remaining work is in Access (OmniAuth callback, provider credentials) and an
operator flag change. Track it as a separate ticket.

## Verification

`bin/rails test` for touched controllers and integration tests, `bun run check`, `bin/rubocop`,
`bundle exec erb_lint --lint-all`. Record results in
`evidence/2026-12-XX-identity-registration-XXXX.md`.

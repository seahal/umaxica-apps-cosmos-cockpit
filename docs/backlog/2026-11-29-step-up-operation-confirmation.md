# Step-Up Operation Confirmation and Unified Flow Mechanism (2026-11-29)

Status: pending (deferred while keeping step-up implementation simple and unified).

## Context

- Base App `/verification` (`app/controllers/base/app/verifications_controller.rb`) currently
  displays a fixed generic title and description (`sign.app.verification.new.title` and
  `sign.app.verification.new.description`) regardless of which protected operation initiated step-up
  verification.
- Protected operations enter step-up through the shared controller concern `VerificationBase`
  (`app/controllers/concerns/verification_base.rb`), which redirects document navigations to
  `/verification` with `return_target: request.path` (plus direct entry points for
  `/identity/mfa/challenge`, `/sessions`, and `/identity/withdrawal`).
- Access (`umaxica-apps-cosmos-access`) owns the Visa PAR/authorize handoff and Auth credential
  ceremony (passkey, TOTP, email OTP), preserving the single-origin WebAuthn invariant
  (`rp_id == origin host` in `app/values/webauthn/relying_party_config.rb`).
- `/identity/telephones` (`config/routes/base.rb`,
  `app/controllers/base/app/identity/telephones_controller.rb`) is currently index-only and has no
  step-up entry point (only legacy `settings_telephone` references remain in `StepUpScopeCatalog`
  and `Base::App::VerificationsController`).
- `/identity/mfa/challenge` enforces a fresh verification, revokes the initiating local Base App RP
  session and refresh credential on success (`app/operations/rp_step_up_evidence_installer.rb`,
  `app/controllers/base/app/verification/oidc/callbacks_controller.rb`), and preserves the session
  on cancellation or failure.

## Deferred Goals

1. **Operation confirmation (purpose display) on Base `/verification`**:
   - Before redirecting the user to Access for authentication, clearly state which operation the
     step-up verification is for (and any post-verification effect such as sign-out on
     `/identity/mfa/challenge`).
   - Resolve the displayed copy strictly on the server from validated operation/target metadata
     (`RpTargetLinkUri.normalize` / catalog allowlist) to explicit i18n translation keys; never
     render untrusted query text.
   - Keep the existing Base/Access trust boundary and WebAuthn RP ID / origin invariants unchanged.
2. **Keep step-up and post-step-up session behavior on one simple shared mechanism**:
   - Design item 1 and any post-step-up session handling (item 2, including evaluating uniform
     session rotation / same-RP tab state clearing versus keeping the 300-second
     `RpBaseAppSessionStepUpEvidence` model with `/identity/mfa/challenge` as an explicit sign-out
     case) so that all step-up flows stay on the same controller-concern architecture rather than
     splitting into ad-hoc per-operation implementations.

## Open Questions for Future Implementation

- What is the simplest way to attach operation confirmation metadata to the shared
  `VerificationBase` concern / `StepUpScopeCatalog` without adding repetitive per-controller code?
- Should normal step-up flows continue preserving the active RP session with 300-second step-up
  evidence (matching standard financial-grade transaction reauthentication while keeping
  `/identity/mfa/challenge` as explicit sign-out), or rotate the RP session and clear same-RP tabs
  uniformly across all step-up completions?
- When revisiting this area, add explicit failure-path tests for `/identity/mfa/challenge` in
  `test/operations/rp_step_up_callback_test.rb` (confirming session continuity on `login_required`,
  code exchange refusal, and ID Token verification failure) to complement the existing success and
  cancellation tests.

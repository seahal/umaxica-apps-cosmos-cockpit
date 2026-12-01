# First-method and passkey enrollment secrets are placed in URLs

- **ID:** SEC-2026-11-29-17
- **Title:** Enrollment attempt and result references persist in browser history contrary to
  contract
- **Classification:** Security Requirement Gap
- **Status:** Open
- **Severity:** Low
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-14.2.1 and v5.0.0-14.3.2.
- OWASP WSTG 4.2: 4.4.6 and 4.6.4.
- RFC 9700, section 4.3 (credential leakage through browser history).
- Accepted contracts: `specs/base-app-first-step-up-method/spec.md:18-19` (AC-4) and
  `specs/base-app-passkey-addition/plan.md:202`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `app/controllers/base/app/identity/first_enrollments/admissions_controller.rb:29-33` puts
  `attempt_ref` in the Access redirect query.
- `app/controllers/base/app/identity/first_enrollments/completions_controller.rb:13-17` reads
  `result_ref` from the completion URL, and
  `app/views/base/app/identity/first_enrollments/completions/show.html.erb:2-4` transfers it to the
  POST form.
- `app/controllers/base/app/identity/passkey/enrollments_controller.rb:45-49` and
  `app/controllers/base/app/identity/passkey/enrollment/completions_controller.rb:18-24,42-45`
  repeat the pattern; `app/views/base/app/identity/passkey/enrollment/completions/show.html.erb:2-4`
  carries the reference into the form.
- `config/initializers/filter_parameter_logging.rb:4-7` and `lib/observability_redactor.rb:14-18`
  redact diagnostics but cannot remove browser history.
- The safer existing pattern appears in
  `specs/base-app-social-identity-management/contracts/settings-link-draft.md:61-72`: a public flow
  handle is carried while the result reference is reconstructed server-side.

## Description

Opaque enrollment proof references travel as query parameters and remain in completion links and
browser history. `no-store` and `no-referrer` reduce caching and outbound leakage but do not erase
those URLs. The result reference alone is insufficient because RP session, browser, CSRF, expiry and
attempt bindings remain enforced.

## Root Cause

The newer flows transport raw attempt and result references instead of a non-authorizing public flow
handle with server-side reference reconstruction.

## Preconditions

A copied link, browser profile, history, screenshot or crash report discloses the URL. Additional
session and browser authority is required for credential completion.

## Impact

Sensitive ceremony material is exposed contrary to contract, enabling possible ceremony interference
or denial when another party can bind the attempt first. Direct account takeover was not
established.

## Likelihood

Possible on shared or copied browser state. Real browser-history behavior and exploitation were not
tested.

## Remediation

Carry only a non-secret flow identifier and version. Resolve the attempt using current Client, RP
session, method, browser binding and candidate; recompute the result reference server-side and
verify its stored digest before rendering the POST form. Return to a clean URL after completion.

## Acceptance Criteria

No start or completion URL contains `attempt_ref` or `result_ref`. The form receives the correct
server-derived reference, all ownership/replay checks remain effective, and raw references are
absent from browser history and diagnostics.

## Regression Tests

- Assert redirect locations contain only the approved public handle.
- Assert the GET form's reconstructed reference matches the stored digest.
- Cover wrong session, browser, account, method, expiry and replay.
- Verify browser history retains neither raw reference while `no-store`, `no-referrer`, CSRF and
  idempotent completion remain intact.

## Expanded Scope: Cross-Surface GET Parameter Audit (`auth` / `visa` / `base`)

Added 2026-12-01 (owner decision): before implementing remediation for this finding, expand the
audit beyond first-method and passkey enrollment (`attempt_ref` / `result_ref`) to cover every GET
query and path parameter transmitted across `auth`, `visa` (Access) and `base` (Cockpit).

### Audit Criteria (URL Shared or Leaked to Another Party)

For every GET parameter carried in redirects, links or browser URLs across `auth`, `visa` and
`base`, verify whether sharing or leaking the URL (copy, history, screenshot, proxy logs, Referer)
is safe across four dimensions:

1. **Account takeover / session fixation**: Opening the URL in another browser or session must not
   complete authentication, registration, linking, logout or state-changing actions; browser-binding
   cookies (`HttpOnly`, `SameSite`) and current RP/OP session ownership must be strictly enforced.
2. **Ceremony interference / DoS**: Another party visiting the URL first must not consume,
   invalidate, lock or cancel the original user's ceremony; `GET` requests must not mutate durable
   state.
3. **Information disclosure**: URLs must not expose raw secret proof references, PII (email,
   telephone, account identifiers), `id_token_hint` where avoidable, internal paths
   (`target_link_uri`), or sensitive error details.
4. **Tampering / open redirect / replay**: Modifying or replaying parameters across parties must not
   cause open redirects, Login/Logout CSRF or unauthorized state transitions.

### Required Process

1. **Inventory**: Enumerate all `GET` routes and redirect targets across `auth`, `visa` and `base`
   and classify each parameter as:
   - **Safe public handle** (non-authorizing handle, strictly browser- and session-bound, read-only
     on `GET`).
   - **Protocol-required** (e.g., OIDC `code`/`state`; verify PKCE, short TTL, single-use and
     browser binding).
   - **Requires remediation** (raw secret reference, PII, insufficient binding, or state mutation on
     `GET`).
2. **Coordinated remediation**: Align all parameters classified as requiring remediation to the
   non-secret public flow handle + server-side reconstruction pattern across both `cockpit` and
   `access` in a coordinated change.

### Preliminary Pre-Audit Notes (2026-12-01)

A lightweight pre-audit of `GET` query and path parameters across `access` (`auth` / `visa`) and
`cockpit` (`base`) found no immediate account-takeover bypass; the main open themes are pre-attach
ceremony interference (DoS) and URL/history exposure.

#### Priority Candidates for Formal Audit

1. **Access `entry_ref` (`GET /ceremony`, `GET /verification/handoff`)** —
   `app/controllers/concerns/base_fapi_auth_admission.rb:18-46`: if another browser opens the URL
   before the originating browser attaches, `attach_browser_session!` mutates `issued` to `attached`
   on `GET`, burning the victim's `entry_ref` (pre-attach DoS).
2. **Access `attempt_ref` (`GET /verification/registration/{passkey,email,totp}/new`)** —
   `app/controllers/auth/app/settings_passkeys_controller.rb:34-43`,
   `app/controllers/auth/app/verification/registration/emails_controller.rb:34-39`,
   `app/controllers/auth/app/verification/registration/totps_controller.rb:39-44`: `GET` only
   validates reference format without session/browser binding; counterpart to this finding on the
   Access side.
3. **Cockpit `:binding_ref`, `h`, `s` (`GET /ceremony/:binding_ref/confirmation`)** —
   `app/controllers/base/app/registration/starts_controller.rb:60-78`,
   `app/controllers/base/app/registration/cancellations_controller.rb:28-35`: `:bare` `GET`
   endpoints invoke committers (`ClientRegistrationStartCommitter#call!` /
   `ClientRegistrationCancellationCommitter.call!`). Verify whether a leaked H1 start URL can be
   claimed by another browser before `presented_browser_secret_digest` is bound.
4. **Access & Cockpit `rt` (Jump Return Token)** —
   `app/controllers/concerns/jump_rt_return_verification.rb:11-40`: verify whether
   `JumpRtReturnVerifier` consumes single-use `jti` without browser binding (potential pre-open
   interference).
5. **Cockpit `:id`, `token` (`GET /preference/emails/:id/edit?token=...`)** —
   `app/controllers/concerns/promotional_email_unsubscribe_actions.rb:21-53`: unbound bearer
   capability token in URL (standard for email unsubscribe; record as an explicit reviewed
   exception).
6. **Access `toggle_handoff` (`GET /oidc/toggle`)** —
   `app/controllers/visa/app/oidc/toggles_controller.rb:11-33`: cross-browser opens fail closed
   (`400`), but same-browser `GET` mutates state via `ceremony.cancel!`.

#### Observed Safe / Protocol-Required Parameters

- **Browser- and session-bound handles**: Access `fb`, `result_ref`/`transaction_ref` (browser
  binding checked before consumption), `cancellation_ref`, `transaction_id`, `h` (`guard`),
  `link_handoff`, `link_challenge`, `ticket`, `ri`/`lx`; Cockpit `target_link_uri` (same-origin
  relative normalization), `scope`/`pt`, `flow_id`/`flow_version` (social link completion), and
  `result_ref` on `POST` (though URL/history exposure remains covered by this finding).
- **OIDC / FAPI protocol-required**: `code`, `state`, `iss`, `error`, `request_uri`,
  `id_token_hint`, `post_logout_redirect_uri` (protected by PKCE, `__Host` slot cookies and
  registered URI validation; note `id_token_hint` carries JWT claims in GET URLs if emitted).

#### PII and Caching Check (2026-12-01)

- No raw PII (email addresses, telephone numbers, names) was observed in `GET` parameters across
  `auth`, `visa` or `base`; parameters are opaque handles, signed/encrypted tokens or allowlisted
  values, and ceremony/callback responses generally set `Cache-Control: no-store` and
  `Referrer-Policy: no-referrer`.
- Two items to double-check during the formal audit:
  1. `id_token_hint` on `GET /oidc/logout`: confirm emitted JWTs carry only opaque `sub` values with
     no PII claims, since unencrypted JWTs in GET queries remain readable in logs/history.
  2. Admin/org search queries (e.g., `q` on `base/org` list views): confirm
     `Cache-Control: no-store` and log parameter filtering apply when operators search by email or
     other PII.

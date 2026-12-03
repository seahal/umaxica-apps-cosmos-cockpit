# Re-audit Rails session reset and Inertia history clearing at authentication boundaries

Status: open (audit instruction recorded at the user's request on 2026-11-22). No implementation
change is authorized by this entry.
Baseline: `ee7adee90d120666a83dc8d20065fa5b27773aa0` plus working tree.
Related:
[`2026-11-22-security-audit-visa-logout-inertia-history-cleanup.md`](2026-11-22-security-audit-visa-logout-inertia-history-cleanup.md),
[`2026-11-22-security-audit-non-authoritative-logout-inertia-clear-history.md`](2026-11-22-security-audit-non-authoritative-logout-inertia-clear-history.md),
[`2026-11-21-base-inertia-render-inventory.md`](2026-11-21-base-inertia-render-inventory.md).
The same audit is recorded in Access, Press and Sphere; each repository owns its own result.

## Task

Verify, path by path, that every authentication boundary on every surface of this repository:

1. resists session fixation (the authenticated state cannot be bound to an identifier an attacker
   obtained or planted before sign-in);
2. calls `reset_session` at sign-in, sign-out and forced sign-out (credential expiry, revocation,
   invalid credential), before writing any post-boundary session value;
3. clears Inertia history (`encrypt_history` is enabled) so Back cannot restore signed-in pages.

Enumerate the boundaries from code, not from this entry. Report each as compliant, gap or not
applicable, with file and line. Record observations in `evidence/`; fix only after a scoped decision.

## Checklist per boundary

- Authentication state lives in a credential issued fresh at the boundary (not in the Rails session),
  and no authentication decision reads a pre-sign-in session value.
- Session and credential cookies keep `__Host-` naming, host-only scope, `Secure` and `HttpOnly` in
  production (`lib/jit_session_cookie_config.rb`, `oidc_rp_cookie_name.rb`).
- `reset_session` runs at the boundary; values that must survive are read before it and rewritten
  after it. Pre-sign-in state (OIDC pending flows, nonces, return targets) does not carry over.
- Sign-out also revokes the server-side session or token record. `reset_session` on the cookie
  store does not invalidate copies of an old cookie, so it is cleanup, not revocation.
- `session[:inertia_clear_history]` is consumed by the inertia-rails middleware on the first
  non-redirect response of any kind (`inertia_rails-3.23.0/lib/inertia_rails/middleware.rb:39`).
  Setting it and then rendering ERB, JSON or an error discards it without clearing history. For each
  boundary, confirm the next rendered page is an Inertia page carrying `clearHistory`, or that
  `Clear-Site-Data: "storage"` is actually sent instead.
- Decide whether the per-controller `inertia_share clear_history:` lambdas plus
  `router.clearHistory()` in `src/layouts/SurfaceLayout.tsx` should be removed in favor of the
  built-in renderer behavior (`renderer.rb:30`), which already reads the session flag.

## Starting observations (2026-11-22, read-only, not exhaustive)

- Sign-in: `app/controllers/concerns/oidc_callback.rb:156-157` calls `reset_session` and then sets
  the Inertia flag. Order is correct.
- Forced sign-out: `browser_rp_authentication.rb:476` sets the flag; confirm what renders next.
- Sign-out: `oidc_rp_logout_launcher.rb:82` resets the session. The completion page is ERB
  (`base_sign_out_destination.rb:14`), so the flag set at `oidc_rp_logout_launcher.rb:115` is
  discarded; history clearing relies on `Clear-Site-Data`, which
  `render_browser_safe_logout_completion` (`oidc_rp_logout_launcher.rb:217-220`) removes. Both are
  tracked in the related entries; this audit confirms closure, not a duplicate fix.
- Pages without the `inertia_share` lambda (for example the preference controllers) still clear
  history through the gem's renderer; confirm before removing the duplicated mechanism.

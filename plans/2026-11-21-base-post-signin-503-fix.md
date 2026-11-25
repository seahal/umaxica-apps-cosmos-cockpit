# Base Errors After Sign-In — Fix Prompt (2026-11-21)

From the owner's manual session on 2026-11-21 (`log/development.access.jsonl`,
`log/development.log`). Supersedes items 1 and 5 of
`../umaxica-apps-cosmos-access/plans/2026-11-21-sign-flow-error-fix-prompt.md` with the causes now
traced. Hand the prompt below to Codex in this repository.

## Prompt

```text
Fix the Base errors that appear after sign-in, in umaxica-apps-cosmos-governance. Keep the
architecture. Follow AGENTS.md and the rules it routes to (controllers, authentication boundaries,
session issuance, no-silent-fallback, fail-fast, testing). One item at a time; reproduce, fix,
verify in a browser, commit; do not push. Preserve unrelated uncommitted work. Record reproduction
and result in evidence/ (no tokens, cookies or personal data). Stop an item that needs an owner
decision, record it in docs/backlog, continue.

1. Preference endpoints answer 503 for every signed-in user (highest priority).
   Observed about 170 times: GET /api/v0/preferences/theme, /api/v0/preferences/cookie (App and
   Org) and GET /preference answer 503; event browser_rp.dependency.failed stage=access_state
   detail=AccessOpDataUnavailableError. Anonymous users are fine.
   Traced cause:
   - lib/runtime_role.rb classifies preference, preferences and api/v0/preferences as
     BASE_ANY_PREFIXES (ANY_ROLE);
   - therefore RpCellLocalSession#rp_cell_process? is false for them (it is true only when the
     route owner is rp-base-app-ww or rp-base-org-ww);
   - BrowserRpAuthentication#resolve_browser_rp_access_cookie then hits the legacy shared-process
     branch, which raises AccessOpDataUnavailableError whenever the RP session cookie is present.
   Fix so that a signed-in request to these endpoints resolves the Base RP session the same way
   other Base App/Org controllers do, while the endpoints keep serving anonymous users. Decide the
   smallest correct change (for example resolve through the realm's Base RP cell for these
   controllers, or make the shared branch delegate to the Base cell resolution) and explain it in
   the commit. Remove the legacy branch only if nothing else depends on it; list its other callers.
   Tests: anonymous, signed-in App, signed-in Org, stopped or expired RP session, cookie for the
   wrong realm. Browser: sign in to Base App and Org; theme and cookie preferences load; /preference
   renders.

2. /groups, /accounts, /organizations answer 503 after about 2 seconds.
   GroupsController#index calls avatar_authority.groups (owner API api/v0/avatar, route owner
   domain-avatar). The request ends in 503 after ~2 s with nothing logged, which points to a
   timeout against the domain-avatar owner API in development.
   a) Confirm which service and URL the avatar authority client calls in development, whether
      that role is running, and why it times out.
   b) Fix the development setup or the client configuration so the call succeeds locally (no
      production behaviour change); if the owner must decide how domain-avatar runs in
      development, record the question and stop.
   c) Make the failure observable: log a structured event with the dependency name, outcome
      (timeout, refused, HTTP status) and duration, never a credential or payload, so a future 503
      has a cause in the log.
   Note: GroupsController still uses render inertia:. Do not convert it here; list every Base
   controller still rendering Inertia in docs/backlog for a separate ERB migration.

3. /identity/standing answers 503 together with the access_state failure.
   Re-test after item 1. If it still fails, trace and fix it the same way; otherwise record that
   item 1 fixed it.

Expected for now, do not fix: 401 on /identity/birthdate and /identity/passkeys/* with event
auth.step_up.required (step-up is down until its restoration); 406 on / from
security.browser_block.blocked (old Safari user agent, likely a link-preview fetcher).

For every item: tests for success, refusal and boundaries; scoped bin/rubocop; affected tests;
browser check recorded in evidence/. Report per item: cause, fix, commits, tests, browser result,
open questions.
```

## How to use

Open Codex in `umaxica-apps-cosmos-governance` and paste the text inside the `text` block. Codex
reads AGENTS.md itself; nothing else needs to be attached.

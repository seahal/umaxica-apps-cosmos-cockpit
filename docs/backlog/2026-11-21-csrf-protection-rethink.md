# CSRF protection rethink

## 2026-11-21 owner instruction

On 2026-11-21 the owner asked to reconsider this application's CSRF protection as a whole.

Current state: each surface root controller declares `protect_from_forgery using: :header_or_legacy_token, with: :exception`. Rails 8.2 accepts a request on its `Sec-Fetch-Site` header and falls back to the session authenticity token when that header is `none` or missing. Some surfaces add custom checks that always require a token on unsafe requests (for example `require_authenticity_token_for_unsafe_request!`). Pages carry the token in `csrf_meta_tags` and hidden form fields, and fetch calls send it as `X-CSRF-Token`.

Questions to settle:

- Strategy: decide between `:header_only` (Fetch Metadata only, no token) and keeping the legacy token fallback. State which clients need the fallback, if any.
- Custom token checks: list every check that requires a token beyond the Rails strategy, and decide whether each one stays. With `:header_only`, Rails no longer embeds tokens, and these checks would refuse every request.
- Stale tokens: after `reset_session` (sign-in, sign-out), a page that is still open holds an old meta-tag token. Decide how a long-lived client page refreshes it.
- Coverage: the test environment disables or relaxes forgery protection in some repositories (`allow_forgery_protection`). Decide what runs with protection on, and add tests that refuse cross-site unsafe requests on every surface.
- Inertia: on 2026-11-21, inertia_rails' `XSRF-TOKEN` cookie was turned off because its fixed name cannot carry `__Host-`. Inertia requests now send `X-CSRF-Token` from the meta tag. Confirm this stays correct under the chosen strategy. (Applies to surfaces that use Inertia.)

Done when: the chosen strategy is recorded as a decision, every surface follows it, and tests enforce it.

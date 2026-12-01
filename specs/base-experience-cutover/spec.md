# Base Experience, Cookie Consent, and Affinity cutover

Status: verified

The Phase 1 implementation request authorizes the scope and public behavior in the
[November 29 decision](../../plans/backlog/2026-11-07-experience-consent-affinity-redesign.md). The
owner explicitly approved the proposed DB, Cookie, and API shapes before implementation. The Phase 1
request and data contracts were checked locally. The
[verification record](../../evidence/2026-11-30-base-experience-cutover-P1X4.md) records the
remaining repository-wide gate results.

Base App, Com, and Org switch together. Base App and Org own Account Experience and notification
settings. Each Base host owns its Browser Experience and Consent. Participating hosts own their own
Affinity. Existing Identity behavior and promotional email routes remain in place. Registration
initialization, pre-session review, and changes to authentication issuance are excluded. Preserve
legacy consent evidence, Chronicle events, and adult-gate state.

## Approved shapes

Add independent tables. Browser tables live in each realm's setting database. Account tables live in
the corresponding App or Org zenith database. Use realm-local models and database constraints. Table
names below omit the realm prefix.

| Before                                          | After                                                                                                                                                    | Authority                                                     |
| ----------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
| Legacy Preference rows and per-item option rows | `browser_experiences(id, host, reference_digest, explicit_values, state, expires_at, timestamps)`                                                        | Verified host-local reference and explicit browser writes     |
| Legacy account preference option rows           | `account_experiences(id, actor_id, explicit_values, timestamps)`                                                                                         | Authenticated App client or Org operator, unique per actor    |
| Preference child consent and receipt rows       | `browser_consents(id, host, reference_digest, consented, functional, performant, targetable, policy_version, decided_at, state, expires_at, timestamps)` | Explicit browser decision, applicable policy, and server time |
| None                                            | `browser_affinities(id, host, reference_digest, last_sign_in_method, state, expires_at, timestamps)`                                                     | Server-validated host-local hint                              |
| Legacy enabled/disabled Preference option       | `account_notifications(id, actor_id, web_push_state, timestamps)`                                                                                        | Authenticated account write, unique per actor                 |

All listed fields are non-null. Browser state is `active` or `invalidated`. Notification state is
`unset`, `enabled`, or `disabled`. `explicit_values` is a sparse object such as
`{"region":"us","theme":"dark"}`; named keys allow independent updates and omission denotes an unset
item inside the object. Values use the relevant existing option catalogs. Derived defaults and URL
overlays are never persisted. Region changes remove the four regional override keys. Account reset
clears Experience only. Browser reset invalidates the matching realm, host, and reference on the
writer before clearing the cookie. Resolve reads using the same ownership scope. Lock the affected
row when merging an item update or invalidating it. An invalidated reference cannot authorize a
write or revive its prior record.

The App and Org Account Experience index lists the region selector separately from language and
regional formats, then groups display settings, browser settings, notifications, and reset. The
Identity hub lists Account Experience in its own section. The reset link opens a read-only
confirmation page at `/identity/experience/edit`. Only `DELETE /identity/experience` clears Account
Experience. Consent and Affinity also use separate read-only confirmation pages on all three Base
hosts. `GET /browser/consent/reset` and `GET /browser/affinity/edit` show confirmation forms. Only
the existing DELETE requests invalidate the corresponding browser references.

### Transport

- Before: legacy Preference JWT and browser binding. After: each `__Host-experience`,
  `__Host-consent`, and `__Host-affinity` contains one random 256-bit opaque reference encoded as
  unpadded base64url. Only its digest is stored. Use Secure, HttpOnly, Path=/, SameSite=Lax and omit
  Domain. Lifetime is 180 days for Experience and Consent and 90 days for Affinity. The stored
  expiry is authoritative and expires at equality. Consent policy mismatch requires a fresh choice.
  Updates append a new consent decision and invalidate the prior reference. Historical consent
  evidence remains available under its retention policy.
- Before: legacy display projection. After: a realm-specific compact JWS with a dedicated signing
  purpose, public verification keys for reader services, and payload such as
  `{"v":1,"realm":"app","iat":1000,"exp":1300,"display":{"region":"us","theme":"dark"}}`. Named
  fields support independent display option additions and strict key validation. Only display values
  derived by Base are eligible. The TTL is five minutes. The `__Secure-display-snapshot` Cookie is
  Secure, HttpOnly, SameSite=Lax, Path=/ and scoped to the corresponding registrable domain. The
  compact token uses PS256, the purpose `umaxica-display-snapshot+jwt`, and a maximum of 3,072
  bytes. Its key ID identifies the public key fingerprint. Use separate keys for App, Com, and Org.
  Missing, expired, and invalid projections resolve to defaults with no preference DB access.
  Explicit URL context applies after validation. Writes commit before snapshot publication. A missed
  response can leave the previous projection usable through expiry.
- Before: `/api/v0/preferences/{theme,cookie,web_push}`. After: the specified browser, guest, and
  identity endpoints use GET/PATCH. Theme retains its existing input and response keys, returning
  its existing short codes `sy`, `li`, and `dr` in successful responses. Consent keeps the existing
  input fields and the shared chrome response shape. For example, GET returns
  `{"show_banner":false}` for either valid choice. PATCH accepts `{"consented":false}` or the
  existing nested `cookie` input, and returns
  `{"cookie":{"consented":false,"functional":false,"performant":false,"targetable":false}}` for a
  refusal of all categories. The banner flag is derived from receipt validity. Web Push PATCH
  accepts `{"web_push":"enabled"}` or `{"web_push":"disabled"}`; GET and successful PATCH return
  `{"web_push":"unset"}`, `{"web_push":"enabled"}`, or `{"web_push":"disabled"}` according to server
  state. Existing standard API error envelopes apply.
- Migrations add these tables without data backfill. Keep legacy tables and records through cutover
  and rollback. Update the server-rendered chrome endpoint URLs, forms, request tests, and
  machine-readable API contracts together. Remove legacy Base routes after replacements are wired.

## Acceptance

- AC-1: Routes and verbs match the decision on all three hosts. Com lacks identity and Web Push. App
  and Org retain the existing promotional email and Identity contracts.
- AC-2: Invalid CSRF receives the existing error. Valid requests with mismatched authentication
  state receive direct 401 or 403 even when region is missing.
- AC-3: Request overrides and explicitly saved values resolve in the specified order. Changing
  region clears only the four dependent explicit values.
- AC-4: Accept and refuse suppress the banner. Missing, expired, or invalid consent leaves optional
  cookies disabled. Independent resets preserve the other units and never revive stale references.
- AC-5: Snapshot readers apply allowed request overrides and query no preference database for valid
  or invalid snapshots. Authentication and authorization never use the display projection.
- AC-6: App and Org persist all three notification states with no anonymous or Com access.
  Subscription ownership and delivery checks apply when the delivery system is introduced.
- AC-7: Base provides host-local Affinity reset and reference invalidation. Affinity may only order
  choices when a host offers a choice set and validates its own selection event. Each current Base
  sign entry delegates method selection to Access, so the Base pages retain their standard
  presentation and provide no Affinity recorder.
- AC-8: Public Rails and frontend tests, the requested static checks, and migration verification
  have recorded evidence. No historical consent, audit, or adult-gate data is deleted.

## Rollout and remaining verification

Access owns Auth and Visa readers, and Sphere owns the Warp readers. Roll out those readers with
their realm-specific verification keys before activating the Base issuer. Base-only private signing
keys and reader-only public verification keys are provisioned separately. Base exposes the approved
Affinity reset surface. Affinity writers require a verified host-owned selection event. Base has no
local authentication-method selector. The initial Consent policy version is `1`. Old and invalidated
decisions remain available as evidence pending the applicable retention process.

The existing API route vocabulary ADR approves explicit GET/PATCH declarations at the old paths.
Record the new paths and their exact host and action scopes in the owning ADR before moving the
endpoints. HTML resources use standard Rails update mappings.

The existing Governance PS256 keyset signs snapshots for all three realms. Readers use the local
registry or the matching App or Org Base JWKS. See the
[Display Snapshot architecture](../../docs/architecture/display-snapshot.md). The Base deployment
switches all three settings surfaces together. Rollback restores the previous code and leaves both
the retained legacy data and the additive tables available. New choices remain in the new tables for
a retry of the cutover.

Legacy public request tests that required the removed Preference JWT issuance, binding, browser Web
Push, or shared writer were replaced by route, persistence, authorization, and display tests.
Historical record maintenance and existing identity and unsubscribe behavior have separate tests.

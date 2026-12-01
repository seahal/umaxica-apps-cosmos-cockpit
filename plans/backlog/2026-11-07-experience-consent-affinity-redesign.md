# Experience, Cookie Consent and Affinity redesign

## Status

Phase 1 is implemented for Base App, Com, and Org. Its
[specification](../../specs/base-experience-cutover/spec.md) and
[verification record](../../evidence/2026-11-30-base-experience-cutover-P1X4.md) record targeted
acceptance and remaining repository-wide gate failures. Phase 2 is implemented and locally verified
for App and Org. The separate [Phase 2 specification](../../specs/base-sign-in-completion/spec.md)
tracks the accepted sign-in behavior, ordinary grant delivery, and the one-time Visa Cookie delivery
flow for App and Org. The
[Phase 2 verification record](../../evidence/2026-11-30-base-sign-in-completion-P2V1.md) records
results in both repositories. The coordinated rollout flag remains off.

## Scope

Replace the old Preference redesign with three explicit units:

- Browser Experience and Account Experience, with a derived Display Snapshot;
- Cookie Consent, with its own owner and lifecycle;
- Affinity, limited to non-authoritative browser guidance.

Keep APP, COM and ORG database and credential boundaries separate. Do not revive the old
sign-in/sign-out copy rules, dual writes, `localStorage` or `sessionStorage` design. The detailed
decision history and current item-level states are in
`plans/archive/0003-authentication-handoff-work-logs/five-experience-consent-affinity-log.md`,
sections C0-C15. That archive is historical context; accepted ADRs and any future accepted spec
remain normative.

## Cookie Consent separation decision (2026-11-22)

The owner confirmed that Cookie Consent will be fully separated from Experience and Affinity. Give
it its own controls, browser-scoped state, and lifecycle. Move Cookie Consent out of the Preference
index, and keep consent changes and resets independent of Experience and Affinity.

The proposed browser behavior stores choices per browser without linking them to a user account.
Show the banner only when the current browser has no valid saved choice. Both a valid acceptance and
a valid refusal suppress the banner. Signing in or signing out leaves the browser's choice in place,
and another browser makes its own choice.

### Consent routing proposal (superseded by 2026-11-29 `/browser/consent` decision)

Originally proposed as `/consent`; superseded by `/browser/consent`
(`resource :browser, only: :show` and
`namespace :browser { resource :consent, only: %i(show edit update destroy) }`) in the 2026-11-29
decision below. Keep the per-domain isolation and behavior: expose without requiring sign-in on each
Base `www` host (`www.umaxica.app/browser/consent`, `www.umaxica.com/browser/consent`, and
`www.umaxica.org/browser/consent`), keeping each browser's choice independent for the three
registrable domains.

| Request           | Behavior                                                                |
| ----------------- | ----------------------------------------------------------------------- |
| `GET /consent`    | Show the current browser's choice and the available controls.           |
| `PATCH /consent`  | Save the choice, including an explicit refusal of all optional cookies. |
| `DELETE /consent` | Invalidate the saved choice so the browser can be asked again.          |

An explicit refusal remains a valid choice and suppresses the banner. A reset leaves the browser
without a valid choice, so the banner appears the next time the browser opens an eligible page.
Apply CSRF protection to saves and resets for both signed-in and signed-out visitors.

Leave subdomain cookie sharing undecided until the operating hosts, their owners, and their trust
boundaries are inventoried, including delegated and third-party hosts. Hosting the page at each apex
domain was considered as an alternative. The proposed Base `www` routing does not determine how any
participating subdomain will honor the choice.

The storage format, consent lifetime, and changes that require a new choice remain open design
items. Implementation is pending.

### Consent transport discussion paused

A candidate design keeps a first-party, host-only `__Host-consent` cookie on each Base `www` host.
Only that host receives the cookie and resolves its opaque reference to a server-side consent
record. The `www` host can resolve consent during page rendering.

If another host under the same registrable domain needs the result, evaluate a credentialed AJAX
request to its corresponding `www`. Allow only explicitly approved origins and return only the
consent status in an uncached response. Keep optional cookies disabled until a valid choice is
confirmed. This approach does not depend on third-party cookies or share state across the three
registrable domains.

Before resuming, inventory the hosts that need consent and decide whether they need read access only
or must also submit choices. The cookie scope, cross-origin read contract, and any cross-origin
writes are undecided. Implementation is deferred.

## Affinity storage and presentation (2026-11-22)

Store Affinity in server-side records scoped to the browser and the exact FQDN, independently of
Cookie Consent and account records. The owner confirmed the host-only cookie name `__Host-affinity`.
Set it with `Secure`, `HttpOnly`, and `Path=/`, and omit `Domain`. Store only an opaque reference ID
in the cookie and resolve it within the current FQDN on the server. Detailed implementation
decisions remain open.

Read Affinity and order the available choices on the server. Pass only the ordered choices to the
page. Keep the stored Affinity values and reference ID out of frontend page data and URLs. Use the
normal order when the reference or hint is missing or invalid. The hint affects presentation only.

### Affinity reset routes (superseded path: `/browser/affinity` per 2026-11-29 decision)

Expose a sign-in-independent, singular `/browser/affinity` resource on each Rails FQDN that uses
Affinity (originally drafted as `/affinity`; moved under `namespace :browser` in the 2026-11-29
decision below). Each host owns its routes and acts on the current browser's Affinity for that exact
FQDN. Use `resource :browser, only: :show` and
`namespace :browser { resource :affinity, only: %i(show destroy) }`.

| Request            | Behavior                                                                                                                                |
| ------------------ | --------------------------------------------------------------------------------------------------------------------------------------- |
| `GET /affinity`    | Show an explanation and a reset control for this host. Keep the stored hints and reference ID out of the response.                      |
| `DELETE /affinity` | Invalidate the current browser's Affinity record and clear its host-only cookie. Treat a missing or invalid reference as already reset. |

Apply CSRF protection to the reset. After reset, use the normal presentation order on this host.
Leave other hosts' Affinity, Cookie Consent, Experience, and sign-in state intact. Confirm the
participating Rails host inventory before adding routes.

Implementation is pending.

## Notifications and Web Push direction (2026-11-22)

Separate Notifications from the Display & Language screen. Make Web Push available only to signed-in
users on Base App and Base Org. Signed-out visitors and Base Com have no Web Push settings or
browser permission prompt.

Before implementation, review and amend the
[Preference Extended Option Reference Tables ADR](../../adr/preference-extended-option-reference-tables.md#amendment-2026-11-04-web-push-in-both-experience-stores).
Its current decision allows Web Push settings in Browser Experience, including for signed-out
visitors and Base Com. Decide how existing browser subscriptions behave after sign-out.
Implementation is pending.

## Related sign-in completion proposal

The
[Base App sign-in completion proposal](../../docs/backlog/2026-11-22-base-app-sign-in-completion.md)
places Experience review and initial Avatar selection before Base session issuance. It is under
review as a separate change to the Base and Visa sign-in boundary.

## Experience discussion paused (2026-11-22)

Keep Browser Experience and Account Experience separate. For new account registration, initialize
Account Experience once from explicitly saved Browser Experience values that the server verifies
against the browser that started registration. Exclude request overrides and derived defaults. If
browser values cannot be verified, allow registration to finish with Account Experience unset. A
retry must preserve later account edits.

On subsequent sign-ins, compare the explicitly saved values. With no differences, skip the review
and proceed to initial Avatar selection. With differences, show the affected items and let the user
keep account values, choose browser values to adopt, or skip. Stage any adoption until completion.
See the [sign-in completion proposal](../../docs/backlog/2026-11-22-base-app-sign-in-completion.md)
for the proposed review and session issuance boundary.

### Open: writer placement and cross-host reads

The discussed writer split puts Browser Experience save and reset on Visa for App, Com, and Org, and
Account Experience save and reset on authenticated Base App and Org. Separate the controllers and
fix each write target. App and Org Visa would check their own session state, and Base would check
its own. A state change before submission must not switch the write target. The proposed Com Visa
host would serve browser settings only, without OIDC or account settings. This would require
reviewing the [Visa writer boundary](../../adr/preference-visa-writer-boundary.md) and the
[Visa host contract](../../adr/visa-op-host.md).

A host-only Visa cookie is unavailable to Base. Keep the record reference for writes separate from
any display delivery. Considered options were a signed display-only cookie scoped to each
registrable domain and a short-lived handoff to a specific host. Neither option is selected.
Registration initialization and later adoption still need a server-verified way to read the original
browser's explicitly saved values in the context of the current attempt. A display projection alone
does not authorize a write. Keep App, Com, and Org independent.

Writer placement, the Com host, and cross-host delivery and verification remain open. Implementation
is deferred.

### Decision 2026-11-23: both Experience writers on Base

The owner rejected the Visa writer placement above. The rejection follows from the host-only cookie
problem: Base cannot read a Visa cookie, so every Base display, registration initialization and
adoption would need a cross-host read and verification. No Com Visa host is needed for Experience.

- Place Browser Experience and Account Experience writers on the Base `www` host of each registrable
  domain (App, Com, Org). Keep App, Com and Org independent.
- Use separate controllers for signed-out and signed-in visitors. Do not route both states through
  one controller that branches on session state.
- Control them exclusively by sign-in state. The signed-out controller serves and writes only
  Browser Experience and refuses signed-in requests. The signed-in controller serves and writes only
  Account Experience and refuses signed-out requests. A refusal is explicit; it never redirects or
  falls back to the other write target. A sign-in state change between rendering a form and
  submitting it therefore fails the submission instead of switching the write target.
- Because both writers share the Base host, registration initialization and sign-in adoption can
  read the browser's explicitly saved values on the same host.

Routes (owner decision 2026-11-23), on each Base `www` host:

- `/guest/preference`: the signed-out controller (Browser Experience).
- `/identity/preference`: the signed-in controller (Account Experience), under the existing
  `/identity` namespace for account-owned resources.

`/settings` was not chosen because Base Org already uses it for staff management, and
`/account/preference` because `resources :accounts` already exists.

The existing `resource :preference` routes and their screens will be removed. They stay unchanged
until the new Experience implementation replaces them, and are then removed without a redirect or
alias. `/consent` and `/affinity` do not require sign-in, so both `/guest/preference` and
`/identity/preference` link to them; no shared hub page is added.

Chrome controls (owner decision 2026-11-23). Base chrome currently changes the theme through one
state-agnostic AJAX endpoint per host, `/api/v0/preferences/theme` (GET and PATCH), with the URL
supplied to the page as `endpoint_url`. Under the new design:

- Split the endpoint by sign-in state, following the exclusive controllers: a guest endpoint for
  Browser Experience and an identity endpoint for Account Experience. The server chooses which URL
  to place in `endpoint_url` when rendering; the frontend does not decide. A PATCH after a sign-in
  state change is refused, and the existing frontend then leaves the applied theme unchanged.
- Move the cookie-consent API (`preferences/cookie`) to the Cookie Consent unit, and keep the Web
  Push API on the identity side only.
- Auth and Visa have no Experience controls. Unlike Jump and Away, they must still reflect the
  visitor's Experience (language, theme and other display values) when rendering (resolved in the
  2026-11-29 decision below: signed Display Snapshot cookie as base, overlaid by explicit
  `ri`/`lx`/`ct`/`tz` request parameters).
- Future, low priority: a language switcher on Auth and Visa, similar to the one on Google's sign-in
  pages. Not part of this redesign. It must not write Experience records unless a later decision
  assigns Auth or Visa a writer role.

(The 2026-11-23 open items above — cookie/record pattern, route paths, nested screens and HTTP
methods, refusal status, and cross-host display delivery — are updated by the 2026-11-29 decision
below. Amendments to [Visa writer boundary](../../adr/preference-visa-writer-boundary.md) and other
owning ADRs remain required before implementation.)

### Decision 2026-11-29: `/browser`, `/guest/experience`, `/identity/experience`, and aligned API namespaces

The owner updated the 2026-11-23 routing and naming decisions:

- **Browser-scoped namespace (`/browser`)**: use both `resource :browser, only: :show` and
  `namespace :browser` for sign-in-independent, browser-owned resources:
  - `/browser` (`GET`): browser settings entry/index page (kept even when linked directly from
    guest/identity screens).
  - `/browser/consent`: Cookie Consent (on each Base `www` host: App, Com, Org).
  - `/browser/affinity`: Affinity reset (on each participating Rails FQDN).
- **Experience route rename**: rename the sign-in-exclusive Experience paths from
  `/guest/preference` and `/identity/preference` to:
  - `/guest/experience` (signed-out only; Browser Experience on Base App, Com, Org).
  - `/identity/experience` (signed-in only; Account Experience on Base App and Org; Base Com has no
    identity).
- **Chrome controls JSON API alignment**: split and align the same-origin JSON endpoints (currently
  `/api/v0/preferences/{theme,cookie,web_push}` via `PreferenceBrowserControlsRegistry`, used by
  shared page-frame UI controls) with the same three namespaces:
  - `/api/v0/browser/consent` (Cookie Consent).
  - `/api/v0/guest/experience/theme` (Browser Experience theme toggle).
  - `/api/v0/identity/experience/theme` (Account Experience theme toggle).
  - Identity-only Web Push API under `/api/v0/identity/...` (exact notification resource name to be
    confirmed).
- **Guest root omitted**: do not add `resource :guest, only: :show` (avoid expanding the attack
  surface); use `namespace :guest` only, with `/guest/experience` as the entry point.
- **Experience items and Rails-way actions**:
  - Carry over the 11 display/language items (`calendar`, `clock`, `currency`, `density`,
    `language`, `motion`, `pagination`, `region`, `screen`, `theme`, `timezone`) under both
    `namespace :guest { namespace :experience }` and
    `namespace :identity { namespace :experience }`.
  - Model Experience reset, Cookie Consent, and Affinity in the Rails way using standard singular
    `resource` CRUD actions:
    - `resource :browser, only: :show` with `namespace :browser` containing
      `resource :affinity, only: %i(show destroy)` and
      `resource :consent, only: %i(show edit update destroy)` (separate `edit` to stay consistent
      with Experience item screens).
    - `namespace :guest` containing `resource :experience, only: %i(show destroy)` and
      `namespace :experience` with the 11 items (`only: %i(edit update)`).
    - `namespace :identity` (App and Org only) containing
      `resource :experience, only: %i(show destroy)`, `namespace :experience` with the 11 items
      (`only: %i(edit update)`), and `resource :notification, only: %i(edit update)`.
- **Explicit refusal response (scoped to the new routes only)**: do not redirect on sign-in state
  mismatch. Scope this behavior strictly to the new `/guest/experience*`, `/identity/experience*`,
  and `/identity/notification` routes (and their corresponding `/api/v0/...` endpoints); do not
  alter existing `/identity/*` routes (sessions, passkeys, standing, etc.). Return
  `401 Unauthorized` for signed-out requests to the new identity routes and `403 Forbidden` for
  signed-in requests to the new guest routes. HTML endpoints respond with a plain-text error
  (`render plain:`), since normal navigation does not lead visitors to the wrong surface; JSON API
  endpoints return standard JSON error responses. Callback order on these new controllers: CSRF
  verification runs first for state-changing requests (invalid CSRF returns the normal CSRF error),
  followed by authentication resolution, the `401`/`403` exclusivity check, and then `set_region`,
  so a mismatched request without `ri` returns `401`/`403` directly instead of redirecting.
- **Legacy route and data cutover table (app cutover separated from physical deletion)**:
  - `preference/emails` (Base App and Org promotional email unsubscribe): **keep in place** as the
    sole remaining route under `/preference` until its dedicated redesign
    ([2026-11-03-promotional-email-unsubscribe-redesign.md](2026-11-03-promotional-email-unsubscribe-redesign.md))
    moves it (proposed: Exit).
  - `preference/customization` (App, Com, Org): **remove** and replace with
    `DELETE /guest/experience` and `DELETE /identity/experience` (resets Experience only; leaves
    Cookie Consent and Affinity untouched).
  - `preference/cookie` and `/api/v0/preferences/cookie`: **remove** and replace with
    `/browser/consent` and `/api/v0/browser/consent`.
  - `preference/notification` and `/api/v0/preferences/web_push`:
    - On Base App and Org: **move** to `/identity/notification` and `/api/v0/identity/...`
      (signed-in only).
    - On Base Com: **remove** (no Web Push on Base Com).
  - `preference/{calendar,clock,currency,density,language,motion,pagination,region,screen,theme,timezone}`
    and `/api/v0/preferences/theme`: **remove** without redirect or alias once replaced by
    `/guest/experience/*`, `/identity/experience/*`, and the split theme APIs.
  - Legacy persisted data separation:
    - **Ordinary display preferences (legacy Preference rows)**: breaking cutover — start fresh with
      no data migration or compatibility layer, and stop application reads/writes on cutover.
    - **Evidence, audit, and regulatory state (legacy consent receipts/evidence, Chronicle audit
      events, and adult-gate state)**: retain existing records during Phase 1 (do not physically
      drop or purge them as part of the display-preference cutover). Any future archival or physical
      deletion requires separate review and explicit approval against retention rules.
- **Region (`ri`) and Language (`lx`) precedence and regional-bundle behavior**:
  - Region resolution: explicit valid `?ri` -> explicitly saved region -> default `jp` (`ri` remains
    mandatory request context).
  - Language resolution: explicit valid `?lx` -> explicitly saved language -> `?ri`-derived language
    (`jp` -> `ja`, `us` -> `en`) only when language is unset -> default `ja`.
  - Regional-bundle reset on region write: keep the behavior that changing `region` switches
    language, date format, clock format, and currency together to the new region's defaults, but
    implement it by saving only `region` explicitly and clearing explicit saved values for those
    four dependent items so they derive from the new region (preserving a clean distinction between
    explicit user choices and region-derived defaults). UI grouping into Region / Localization /
    Display sections can follow after the working baseline is in place.
- **Unified host-only opaque reference pattern on Base**:
  - Use the same storage/cookie pattern across all three browser-scoped stores: host-only cookie
    (`Secure`, `HttpOnly`, `Path=/`, no `Domain`) carrying only an opaque reference ID resolved to a
    server-side DB record:
    - `__Host-affinity` (per participating FQDN)
    - `__Host-consent` (per Base `www` host: App, Com, Org)
    - `__Host-experience` (per Base `www` host: App, Com, Org; Browser Experience)
  - Reset (`DELETE`) invalidates the server-side record and clears the cookie; stale/invalidated
    references never revive old values.
- **Cross-surface implementation strategy (App + Com + Org together)**:
  - Implement App, Com, and Org in parallel so shared controller/screen/model behavior is factored
    cleanly into Concerns from the start, while keeping APP, COM, and ORG database, credential, and
    cookie boundaries strictly isolated (Base Com has `browser` and `guest` only; no `identity` or
    Web Push).
- **Web Push (`/identity/notification`) contract**:
  - Persist setting state as an explicit NOT NULL three-state value (`unset`, `enabled`,
    `disabled`), distinguishing explicit opt-out (`disabled`, suppresses prompts/nudges) from
    `unset`.
  - Delivery/subscription invariants (to be recorded in the amended ADR as mandatory acceptance
    gates when actual PushSubscription storage and delivery jobs are introduced): on sign-out,
    stop/invalidate queued and future delivery for browser subscriptions bound to that
    browser/session; on sign-in as a different account in the same browser, never inherit the prior
    account's settings or subscriptions and detach any reused browser subscription endpoint from the
    prior account.
  - Because no PushSubscription storage or delivery pipeline exists in the repository yet, Phase 1
    scope covers amending
    [adr/preference-extended-option-reference-tables.md](../../adr/preference-extended-option-reference-tables.md)
    (removing Base Com / signed-out Web Push and recording the delivery/sign-out invariants),
    persisting the three-state setting, implementing `/identity/notification` (HTML and JSON API),
    and removing Base Com's Web Push API.
- **Cross-host Experience delivery (Display Snapshot Cookie)**:
  - Base issues a read-only, signed Display Snapshot cookie scoped to each registrable domain
    (`Domain=.umaxica.{app,com,org}`) so non-Base hosts (Warp, Auth, Visa, etc.) render display
    values with zero DB queries. Explicit request parameters (`?ri`, `?lx`, `?ct`, `?tz`) overlay
    the snapshot per request.
  - **Payload and exposure boundary**: because `Domain=.umaxica.{app,com,org}` sends the cookie to
    all subdomains (including delegated/third-party hosts under that domain), carry only
    non-sensitive display values (language, theme, timezone, date/clock format, currency, density,
    motion, pagination, screen, region). Never include Consent, Web Push, or account identifiers,
    and never treat the snapshot as write authority.
  - **Freshness and failure behavior**: Base overwrites or clears the cookie on every Experience
    write, reset, sign-in, and sign-out response. Because non-Base hosts verify the signature
    without DB lookups, server-side immediate revocation is not guaranteed if a response is missed
    or a stale cookie is replayed; bound the stale window with a short signed TTL (refreshed on Base
    visits; exact TTL to be finalized in the spec). Missing, expired, or invalid snapshots fall back
    to default display values with zero DB access.
- **Workstream split (Base standalone cutover vs. auth-flow integration)**:
  - **Base cutover (Phase 1 — current target)**: standalone breaking cutover on Base App, Com, and
    Org covering Experience, Cookie Consent, Affinity, Notification settings, route/API split,
    legacy display-preference retirement, Display Snapshot delivery, and `ri`/`lx` precedence fix,
    with no changes to Auth/Visa session issuance.
  - **Auth-flow integration (Phase 2 — approved direction 2026-11-30)**: registration-time
    initialization of Account Experience from Browser Experience and pre-session Experience diff
    review during sign-in completion across **Base App and Base Org** together, adopting the pending
    sign-in completion boundary in
    [2026-11-22-base-app-sign-in-completion.md](../../docs/backlog/2026-11-22-base-app-sign-in-completion.md#owner-decisions-2026-11-30)
    (host-only pending cookie capped at 30 min, diff shown only when both stores have differing
    explicit values, Browser Experience preserved, final commit order: Visa activation -> Base RP
    session issuance -> staged Account Experience apply & Display Snapshot refresh, with step-3
    transient failure leaving sign-in completed).
- The approved Phase 1 shapes, lifetimes, and open verification items are tracked in the cutover
  specification.

### Naming confirmation (2026-11-30): keeping `/browser`

- Reviewed whether `/browser` (as in `/browser`, `/browser/consent`, `/browser/affinity`) is the
  right term for the cookie-jar/profile scope or whether an alternative such as `instance` should be
  used.
- Confirmed keeping `/browser`:
  - Matches user-facing Web conventions ("this browser") and existing repository terminology
    (`Browser Experience`, `browser_consents`, `browser_affinities`, `browser_binding`).
  - Avoids ambiguity and collisions introduced by alternatives: `instance` is unclear to visitors
    and overloaded across servers/containers/objects; `device` falsely implies cross-browser sharing
    on the same machine; `client` collides with the App principal model (`Client`); `profile` can be
    confused with account/Avatar profiles.
  - Handle profile/private-window separation through screen help copy (stating that settings apply
    to the current browser and are not carried over to other browsers or private windows) rather
    than renaming the route namespace.

## Work before implementation

1. Resolve the remaining items in `five.md` C5: cookie and JWS shape/lifetime/recovery; Display
   Snapshot freshness and delivery failures; Affinity recording, retention and reset; independent
   Browser/Account resets; Cookie Consent evidence and identifier; route/method ownership and PUT
   behavior; accepted ADR amendments; legacy notification and Chronicle/adult-gate handling; Web
   Push binding and explicit disabled-vs-unset semantics; and the durable location/version of the
   accepted design.
2. Update the owning ADRs and create an accepted spec with observable acceptance tests, DB and
   cookie shapes, lock/write order, retention, reset behavior and recovery outcomes. Obtain the
   required data-shape approval before migrations or persisted/API shape changes.
3. Reconcile the spec with current code, schema, routes, localization and tests. Record the
   before-state and a per-acceptance verification plan.
4. Implement and verify each unit independently, then run the affected authentication boundaries and
   full suite. Keep failures classified against the captured baseline.

## Bounded work already recorded

`five.md` C9.1 records prior bounded UI and test slices: theme order, non-persisting notification
scaffolding, a method rename and `PreferenceSelect` synchronization. They do not implement any of
the three persistence units and must not be used as acceptance evidence for this redesign without
rechecking their cited tests in the implementation work.

## Open defect: region overlay overrides the saved language

Recorded 2026-11-07 during the two.md acceptance run; the owner assigned the fix to this redesign
(five.md) instead of the two.md acceptance work. Not fixed.

- Observed: on `https://www.umaxica.app/preference/language/edit`, `?ri=jp` renders Japanese even
  when English is saved, and `?ri=us` renders English even when Japanese is saved. A request without
  `ri` (for example the Auth `/social/google/callback`) uses the saved language.
- Cause: `PreferenceRequestOverlay#overlay_language`
  (`app/controllers/concerns/preference_request_overlay.rb`) resolves `lx`, then the language
  inferred from `ri` (`jp` → `ja`, `us` → `en`), then the saved `Actor.preferences.language`.
- Conflict: the Accepted `adr/localization-preference-flow.md` orders language as `?lx`, then the
  explicitly saved language, then `?ri` seeding only for users with no language set, then the
  default `ja`. The code places `ri` above the saved language.
- Design input: the `explicit_fields` marker that told a saved language from a default was removed
  by the WU-7 cutover, so the fix has to define what counts as a saved language in the new shape
  (for example, a language present in the verified Preference JWT) and check whether any writer
  stores a region-inferred language as if it were chosen.
- Acceptance for the fix: with a saved language, both `?ri=jp` and `?ri=us` render the saved
  language on Base, Auth and Visa; `?lx` still overrides for that request; without a saved language,
  `ri` still seeds the language; covered through public requests.

### Update 2026-11-23: owner review and related findings

The owner considers query parameters overriding the cookie the intended behavior, and treats `ri` as
special: it is mandatory request context, unlike optional parameters such as `lx`. The owner has
settled part of the implementation direction; fix first, then verify. The findings below come from
code reading and the development log. They are not reproduced yet.

- `ri` absent: `set_region` redirects with `ri` from `get_region`, but the region is never read from
  the cookie. Issued Preference tokens use the anonymous realm shape, whose closed key set
  (`SecurityJwtPreferenceTokenCodec::ANONYMOUS_PREFERENCE_VALUES`) has no region, and
  `PreferenceGlobal#preference_context_from_hash` omits `ri` for that shape. The redirect therefore
  always adds `ri=jp`, even when `us` is saved.
- Because `ri` is always present after that redirect and `overlay_language` ranks it above the saved
  language, a saved language that differs from the `ri`-derived language is not shown.
- Redirect chains drop `ri`: sign-out passed
  `post_logout_redirect_uri=.../sign/out/completion?ri=us`, then the browser reached
  `https://www.umaxica.app/` without `ri` and was redirected to `?ri=jp`. `/preference` showed the
  same pattern. The owner also observed `/dashboard?ri=us` ending at `?ri=jp`; that request was not
  found in the log.
- The ADR is internally inconsistent: the Decision section says explicit `ri` wins and must not be
  rewritten, while the 2026-05-30 note limits `ri` language seeding to users without a saved
  language. Reconcile it with the chosen direction.

Verification after the fix, through public requests on Base, Auth and Visa:

- A valid explicit `ri` is kept across redirects (sign-out completion, root, `/preference`,
  `/dashboard`).
- A request without `ri` receives the saved region, falling back to `jp` only when none is saved.
- Language resolution matches the reconciled ADR for each `ri`, `lx` and saved-language case.

Blocker for reproduction (2026-11-23): Preference screens return 500 in development because the
replica database at `127.0.0.1:15433` refuses connections (`PG::ConnectionBad`).

## Handoff

The detailed C5 list, C9.1 implementation state and C9.2 ADR conflicts are copied into the handoff
archive and summarized in `plans/2026-11-07-handoff-status.md`. Resume with design decisions; do not
infer owner approval from the old work log.

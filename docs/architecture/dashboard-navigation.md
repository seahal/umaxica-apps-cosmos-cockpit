# Intentional Dashboard Navigation

The dashboard is a human-facing entry point, not a route catalog or a QA sitemap. A dashboard link
must answer both of these questions:

1. Is the destination an implemented GET page that a person can inspect or use?
2. Is the destination not already reachable through an intentional domain hub?

The preferred navigation shape is:

```text
Dashboard -> domain hub -> child functionality
```

## Current surface hubs

The app dashboard links to its existing top-level account, organization, Avatar, switcher, and
Identity hubs, plus Preference, Billings, Groups, and the safe PWA offline page. The com and org
dashboards retain their existing top-level hubs and link to Preference and the safe PWA offline
page. Identity remains a dashboard-level hub where the surface exposes it; its human-facing child
pages are linked from the Identity index, not repeated on the dashboard.

Preference is the settings hub. Where the surface implements them, its index links to Calendar,
Clock, and Currency in addition to the existing Region, Timezone, Language, Motion, Density,
Pagination, Theme, Cookie, and customization/reset pages. Existing route helpers carry the supported
`ri`, `lx`, `ct`, and `tz` context; a navigation change must preserve that behavior.

The App and Org dashboards share a renderer for their Persona menu and ordered link sections. Their
controllers own the links for each surface. Org keeps its description and only includes the
Administration section when the operator has a capability for an available console.

The org Avatar show page exposes its existing edit page through a normal GET navigation action. This
is a navigation-only reachability link: it does not add Avatar lifecycle, ownership, RBAC, or create
behavior. The app Avatar create decision remains unchanged.

## Base app resource links

On Base app, the organization hub names the organization and links to its group and membership pages
when authorized. Membership reads run inside the browser request and show only the signed-in
client's own entries, labeled by unit. The hub and membership pages do not advertise creation or
editing until those actions can persist an authorized change.

The Base App dashboard menu displays the selected Persona and links to Display preferences
(`/identity/experience`) and the context switcher (`/identity/switcher`). The dedicated Inertia page
receives that menu separately from the ordered Primary and Development link sections. Its
destination links use document visits. The separate Identity link remains the signed-in identity
hub. The primary Persona link opens the Persona directory at `/personas`.

The Base app dashboard links to the Sessions hub at `/sessions` immediately above Identity. That hub
links to the active session inventory at `/identity/sessions` and account standing. The Identity
hub's Sessions section links directly to the inventory and to `/identity/activities`. The activity
page links back to Identity. Profile contains only Birthdate. Contact methods groups the email and
telephone links with the Google and Apple links, whose connection status appears under the Social
connections subheading. The Base App Identity Inertia page renders ordered navigation lists from its
controller, with provider status supplied as row descriptions. Its child links use document visits
because some destinations require browser redirects or render standalone pages.

Resource lists link to their implemented GET children. Avatars exposes New, Show, and Edit, with
parent links back to the list or detail. The telephone list exposes `/identity/telephones/new` and
retains the existing verification-registration entry. The session inventory shows active sessions
for the signed-in account and offers revocation controls for other sessions. Groups renders its
authorized entries and follows their existing JSON detail endpoints with ordinary document links.

Organization detail exposes the membership index, new entry, and policy-authorized membership show
and edit links, keeping those entries within three links from Dashboard. The membership pages are
navigation shells around the existing incomplete management endpoints; they show that management is
unavailable and do not introduce mutation forms. Existing JSON index/show responses remain
unchanged. Membership links are filtered by the same policy used at their destination.

These additions apply to Base app only. Shared React components render additional links only when
the app controller supplies their destination props; com and org controllers retain their payloads.

## Exclusions from normal navigation

The following are not dashboard or hub destinations:

- callback and OAuth/OIDC ceremony intermediates;
- POST/PATCH/PUT/DELETE-only mutations;
- machine, health, JSON-only, service-worker, `robots.txt`, and `sitemap.xml` endpoints;
- state-dependent remediation and step-up intermediates;
- session-limit or other screens that require a specific transient state;
- resource-specific routes without a selected resource;
- bearer-capability URLs, including tokenized promotional-email unsubscribe URLs.

The promotional unsubscribe flow uses a real bearer capability. Until the repository has an existing
safe preview mechanism that renders the page without minting or accepting a real token, the
dashboard must not embed a tokenized unsubscribe URL. QA should exercise the existing controlled
flow or a future development/test mailer preview; a dashboard link is not a reason to weaken the
production contract.

The PWA offline page is an exception because it is a safe human-facing GET page that is otherwise
normally reached only as a service-worker fallback. Link the page, never the service worker itself.

## Review rule

Before adding a dashboard link, trace the existing route, controller, authorization boundary, and
parent hub. If the parent hub can intentionally reach the page, improve that hub instead. After a
change, inspect the rendered props and route helpers for each surface and check that the dashboard
has not accumulated child links that duplicate Preference or Identity navigation.

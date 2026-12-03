# Base Experience and browser settings

Base App, Com, and Org own Browser Experience, Cookie Consent, and the Base Affinity reset surface
for their respective hosts. Base App and Org also own Account Experience and notification settings.
Com has no account settings surface.

On Base App, signed-out visitors can open the guest dashboard at `/guest` and follow its link to
`/guest/experience` with their region preserved. Signed-in visitors receive a 403 at `/guest`.
Signed-out visitors on all Base hosts can also open `/guest/experience` directly. Signed-in visitors
on App and Org use `/identity/experience`. Each writer has a fixed target. State mismatch produces
an explicit refusal before region normalization. Unsafe requests retain the surface's CSRF
protection. The Account Experience index uses the same single-panel list as Guest Experience, with
section headings for its account settings. Account reset still opens its own confirmation page. The
existing promotional email unsubscribe routes retain their own token-authenticated flow.

The browser index is `/browser`. Each browser unit uses a distinct host-only Cookie reference, and
each reference resolves only within the owning realm and exact host. Reset invalidates the record
before clearing the Cookie. Consent is independent of identity. Either a valid acceptance or refusal
suppresses the banner, and optional processing requires applicable affirmative consent. On Base App,
Com, and Org, a successful browser consent save returns to `/browser/consent/edit`. The separate
`/browser/consent/reset` confirmation still returns to `/browser/consent` after a reset. Both
redirects preserve the region context. Web Push settings belong to the signed-in App or Org account.
Subscription delivery is a separate future contract.

Persist only explicit display choices. Request-local overrides apply during display resolution. A
region change clears explicit language, calendar, clock, and currency values so regional defaults
apply again. Base distributes a short-lived signed, display-only snapshot to its own registrable
domain. Reader surfaces verify and derive display values without consulting the Preference database.
The snapshot carries no consent, notification, or identity state.

See the [Phase 1 specification](../../specs/base-experience-cutover/spec.md) for rollout, storage
shapes, and acceptance. Historical Preference consent evidence, Chronicle events, and adult-gate
data remain retained.

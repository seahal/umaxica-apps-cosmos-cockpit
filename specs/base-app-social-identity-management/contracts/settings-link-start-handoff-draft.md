# Settings social link browser start handoff

Status: accepted by the owner, 2026-11-23. The settings link storage, signed Access exchanges and direct browser return
are accepted in [the link contract](settings-link-draft.md). This draft covers only the outbound
Base App to Access browser handoff.

## Before

No browser-facing start handoff exists. The signed admission API redeems an opaque attempt
reference. The reference must reach Access without appearing in a browser URL. A public flow
handle can locate a flow but grants no authority.

## Proposed exchange

1. After a Step-Up-protected Base App POST issues an attempt, redirect to Access with the public
   flow ID and version. The Access GET only shows a continuation form.
2. Access accepts a same-origin, CSRF-protected continuation POST. It redirects to a fixed Base
   App preparation URL carrying an Access-signed, short-lived challenge. Access derives the
   challenge's browser digest from its own host-only Rails browser binding. The challenge cannot
   perform or submit a provider verification.
3. Base App checks the signed challenge and rechecks the flow version, its live initiating RP
   session, and its own host-only browser binding. On a same-origin, CSRF-protected POST, it
   signs a purpose-bound handoff and encrypts it to Access. The handoff is addressed to Access,
   expires within 60 seconds or at the attempt deadline, and includes the exact challenge
   reference and Access browser digest. It is encrypted to an Access recipient key using the
   repository's established authenticated encryption profile. The redirect parameter contains
   only ciphertext, with request logging filtering and `no-referrer` on these pages.
4. The Access return GET renders a local form. Its same-origin, CSRF-protected POST verifies the Governance signature after opening the
   envelope, checks the Access Rails browser binding and the flow before passing the opaque reference to
   the existing signed admission API. The Governance attempt transition consumes it once. Access
   then starts only the provider named by the admitted attempt.
5. The provider result follows the approved candidate API and direct return to Base App. The
   start handoff creates no account binding, OP session or authentication evidence.

Proposed payloads, in addition to standard issuer, audience, purpose, issued-at and expiry
fields:

```json
{
  "access_challenge": {
    "flow_id": "public-id",
    "flow_version": 0,
    "challenge_id": "one-time-reference",
    "access_browser_digest": "keyed-digest"
  },
  "sealed_base_app_handoff": {
    "flow_id": "public-id",
    "flow_version": 0,
    "challenge_id": "one-time-reference",
    "access_browser_digest": "keyed-digest",
    "attempt_ref": "opaque-reference-inside-encrypted-envelope"
  }
}
```

Access owns the challenge and its browser digest. Base App checks its own independent browser
binding and creates the encrypted handoff. No new database columns are required. For attempts
issued by this implementation, Base App derives the opaque reference from the unique flow ID and
a dedicated HMAC key, checks the stored digest before handing it off, and retains the existing
single-use admission transition. Neither raw browser secret enters an exchange. The browser
carries no raw attempt or result reference in a URL.

Verify both same-origin CSRF boundaries, a copied challenge or envelope in another browser,
tampering, replay, expiry, and completely independent attempts in two tabs. Use the existing RSA-OAEP-256 and A256GCM envelope profile with a distinct type and Access
recipient key binding. Confirm the exact key ownership and distribution before implementing it. If the chosen implementation changes the
approved shape, obtain explicit review for the change.

## Access provider callback isolation

Access reuses the provider configuration, PKCE and ID-token nonce enforcement from the
existing Google and Apple strategies. The settings arm has a distinct request entry and
shares the provider's registered callback URL. It keeps its OAuth session data in an
encrypted, host-only, HttpOnly, SameSite=Lax cookie keyed by the digest of the random OAuth
state, with an expiry bounded by the admitted attempt and the existing OAuth callback
state lifetime. The cookie is bound to the Access browser digest. State is an opaque
selector and carries no attempt, Client or provider credential data. The existing
`client_oauth_callback_states` registry claims the callback once using a distinct
`settings_link` intent after the cookie and browser checks. A missing or invalid cookie
cannot consume another browser's callback. Settings callbacks use the settings candidate
API and the fixed Base App return. They do not use the sign-in or registration context.

This keeps transient OAuth context out of server-side persistence. Apple retains query
response mode, so the top-level callback can use the same cookie policy as Google.
Acceptance must exercise two same-provider attempts in separate tabs, a copied state in
another browser, replay, expiry, and concurrent sign-in and settings attempts.

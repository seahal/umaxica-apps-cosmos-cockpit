# Base App step-up purpose and session replacement

Status: implementing. Scope and acceptance approved by the owner on 2026-11-29.

Base App explains the reason for a pending verification before sending the browser to Access.
Successful ordinary verification replaces the Base App RP session on the same live Visa grant. This
is a follow-up to the [Base FAPI step-up specification](../base-fapi-step-up/spec.md). The Auth
ceremony, WebAuthn origin and RP ID, and Base Org flow are outside this change.

- AC-1: Use fixed translated copy for supported verified return paths, generic copy for other valid
  paths, and reject invalid paths. Telephone inventory keeps the generic copy.
- AC-2: A verified ordinary Base App callback receives a fresh Visa refresh credential. Revoke the
  old RP session and refresh credential, create a replacement on the same OP binding, and record the
  verified authentication and 300-second step-up evidence in one RP transaction. Preserve the
  original absolute session deadline and redirect with new browser credentials.
- AC-3: Refuse requests using the superseded RP cookie. Notify other same-origin Base App tabs to
  clear Inertia history and reload using a message containing only event kind and timestamp.
- AC-4: Cancellation and failures preserve the old session and refresh credential. An OP successor
  is pending until used, so a lost code exchange response leaves the active token usable.
- AC-5: Successful MFA challenge revokes the current RP session and returns to sign-in with no
  replacement. Cancellation or failure keeps the session. The UI explains the sign-out first.
- AC-6: Retain existing authorization, target validation, FAPI, and browser binding checks.

Verify the Base and OP paths through their public callbacks and token endpoints and verify cross-tab
messages using browser and Vitest checks. See the
[current route and session contracts](../../docs/security/step-up-mfa-status.md).

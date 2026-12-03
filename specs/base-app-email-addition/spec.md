# Base App Email Registration

Status: accepted

The owner requested email registration from the signed-in Base App Identity email page on
2026-11-23. This change covers email for the App realm. Telephone, passkey, TOTP, social identities,
and sign-up remain outside this scope.

## Acceptance

- AC-1. A signed-in client can start registration from the email list after step-up. The
  [first-method flow](../base-app-first-step-up-method/spec.md) authorizes the first email for an
  eligible Normal client. The registration attempt is bound to the App account and RP session that
  started it. A normal-mode client eligible for
  [first-method enrollment](../base-app-first-step-up-method/spec.md) may register their first email
  from the step-up page. This exception uses a distinct admission and result and cannot replace an
  existing address.
- AC-2. Access verifies control of the candidate address. Governance accepts an authenticated,
  unexpired result bound to the same attempt and normalized candidate. A sign-up or step-up result
  cannot complete this registration.
- AC-3. Governance commits the authorized change and audit record together. Cancellation, expiry, a
  revoked session, a mismatched result, and an address owned by another client leave the current
  binding intact. Repeated completion is safe and cannot create a second binding or a second audit
  event.
- AC-4. The browser returns to the regional email list after completion and the list shows the
  resulting verified address.

## Open decisions and dependencies

The accepted [identity binding decision](../../adr/identity-resolution-and-credential-binding.md)
and the `client_emails_effective_owner` unique index permit one effective email per client. The
former registration writer at `f56c805bc` atomically released the previous binding when finalizing
its replacement. First registration and replacement can retain this contract. Keeping multiple
sign-in addresses requires a decision to change it and a separate migration and recovery design.

Access owns proof execution. First-method enrollment uses a signed Base admission, an Access-owned
credential-registration OTP, and a signed candidate submission. Account signup, additional contact
registration after step-up, and replacement have separate purposes. The authenticated addition and
replacement routes still require a dedicated cross-repository contract before the email list can
expose them. The
[historical RP proposal](../op-mediated-step-up/contracts/contact-registration-rp-migration-proposal.md)
documents the supersession of the local OTP implementation.

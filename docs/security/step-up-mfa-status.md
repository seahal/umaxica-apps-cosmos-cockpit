# Step-Up MFA Status

> **Owner supersession (2026-11-13):** Access owns authentication and step-up ceremony execution.
> Governance retains credential records and step-up policy inputs, but its local setup and
> verification bootstrap routes have been removed. When a protected RP action requires an
> unavailable Access ceremony, Governance returns an explicit unavailable response; it does not
> redirect to a local credential-enrollment flow. The historical enrollment and bootstrap behavior
> described below is not a current route contract.

This document describes the credential-availability state used by the Base app and Base org
surfaces. Base com is anonymous-only; Tech does not expose passkey inventory.

Step-up is the product's current `AAL2` boundary. The broader AAL terminology is defined in
`docs/security/authentication-assurance-levels.md`.

## Purpose

Step-up policy inputs describe the credential evidence required by sensitive signed-in actions, such
as credential management, session revocation and withdrawal. They do not start or verify a
credential ceremony in Governance.

## Columns

`multi_factor_id` is the actor policy level. It describes the requested MFA strength and must not be
used as the credential-availability cache.

`multi_factor_status_id` is the credential-availability cache:

| value | name           | meaning                                                                       |
| ----- | -------------- | ----------------------------------------------------------------------------- |
| `0`   | `NOTHING`      | Placeholder only. Runtime checks raise because this is an implementation bug. |
| `1`   | `ACTIVE`       | At least one surface-counting step-up method exists.                          |
| `5`   | `UNCONFIGURED` | No surface-counting step-up method exists. New actors default here.           |

## Surface Criteria

The status is recalculated from surface-specific step-up methods:

| surface | `ACTIVE` when any of these exist                              |
| ------- | ------------------------------------------------------------- |
| `app`   | verified user email, active user passkey, or active user TOTP |
| `org`   | active operator passkey                                       |

When multiple app step-up methods are available, prefer passkey, then TOTP, then email OTP.

### TOTP verification

Access owns the App TOTP ceremony and invokes the signed Governance proof API. Governance
holds the credential secret and performs the one-time code and counter checks.

TOTP is supported only on the `app` surface. `com` and `org` do not gain TOTP enrollment, sign-in,
Step-Up, or settings routes through this status policy. The credential lifecycle and attempt-binding
rules are recorded in `adr/app-totp-credential-lifecycle.md`.

An app TOTP failure belongs to one actor-owned credential. With one active credential the server
selects it; with two active credentials the actor selects by `public_id`. The browser never sends a
database-local credential ID, and a failed guess is never applied to every active credential. The
runtime counter is consecutive and bounded from 0 through 5. The fifth failure changes that
credential to terminal `REVOKED`; a later correct code cannot reactivate it. An active row already
at five or more failures is revoked before a new code is checked, preserving the threshold across
deployment. The database retains its 0..100 storage check for existing rows; application lifecycle
writes do not record counts above five. Only `ACTIVE` and
`INACTIVE` credentials consume one of the two enrollment slots. Revoked rows remain visible in app
settings so the actor can distinguish `REVOKED` from `ACTIVE`, but no reactivation action is
provided.

Telephone numbers, social identities, and passcodes do not count as step-up evidence. This status
document does not specify their use as sign-in inputs.

Email addresses and telephone numbers are contact identifiers. Contact identifiers are PII used for
notification, reachability, or recovery, and ordinary credential-management flows must preserve at
least one usable contact identifier. This contact-identifier minimum is separate from AAL2
availability: deleting a telephone can violate the contact-identifier minimum even though telephone
is not a step-up method.

## Current route behavior

An authorized Base App or Base Org document navigation that needs step-up receives a same-host
303 redirect to `GET /verification` with the original path as its return target. The GET displays
the start form and performs no writes. Scripted requests and service worker re-fetches receive a
plain-text 401 with the RFC 9470 challenge. Both responses use `Cache-Control: private, no-store`.

Base App and Base Org use `POST /verification` to initiate a Visa pushed authorization
request and `GET /verification/oidc/callback` to consume the result. The authenticated
step-up PAR client assertion includes the expected subject and grant identifier, which Visa checks against the live OP grant
before admitting the ceremony. Access owns the
credential ceremony. Governance checks the signed FAPI ID Token and the current RP session,
then stores the reauthentication event in that cell's `rp_session_step_up_evidences` table.
The event is usable in that session for 300 seconds from `auth_time`. A correlated
`access_denied` response closes the pending state and returns the browser to the original
page. The protected operation still requires its own submission.

A browser-binding mismatch or malformed response on a correlated pending
request returns 409 and records a deduplicated rejection audit fact.
An explicit Visa code redemption refusal closes the request as refused.
A Visa transport timeout records an indeterminate outcome.

Credential enrollment remains outside this flow. Base App and Base Org Passkey routes and
Base App TOTP routes expose credential inventory. Protected operations behind a self-call
must first move in-request before they can consume RP-local step-up evidence.

The [RP step-up transition inventory](../mermaid/rp-base-step-up-transition-inventory.md)
identifies the writer and the checks at each transition.

## MFA Reset Recovery

MFA reset is not a step-up method and must not bypass step-up. The former Base app/org MFA reset
routes are retired; this repository no longer exposes that account-recovery workflow.

No Governance reset or bootstrap route remains. If an approved owner-side credential change leaves
no surface-counting credential, `multi_factor_status_id` is recalculated to `UNCONFIGURED`.
Sensitive RP actions then remain unavailable until the owner provides a supported
credential-enrollment path and Access evidence; Governance does not substitute a local enrollment
flow.

## Restricted Mode

A session established through org Emergency Access is not eligible to perform step-up-protected
operations at all, regardless of the credentials the Operator holds. This is an authentication
context decision rather than a freshness one: the ceremony entry is refused, `StepUpResolver` never
reports satisfaction, and the freshness committer refuses to write. There is no separate Emergency
step-up mechanism, and normal step-up behaviour is unchanged. See
`docs/security/org-emergency-access.md`.

The [TOTP credential failure lifecycle](../mermaid/client-totp-credential-lifecycle.mmd) and
[transition inventory](../mermaid/client-totp-credential-transition-inventory.md) identify the
row-locked counter and revocation writer.

# Step-Up MFA Status

> **Owner supersession (2026-11-13):** Access owns authentication and step-up ceremony execution.
> Governance retains credential records and step-up policy inputs, but its local setup and
> verification bootstrap routes have been removed. When a protected RP action requires an
> unavailable Access ceremony, Governance returns an explicit unavailable response; it does not
> redirect to a local credential-enrollment flow. The historical enrollment and bootstrap behavior
> described below is not a current route contract.

A signed-in Base App client with Normal security mode can register a first passkey, verified email
address or authenticator app from the verification page. Access verifies the credential proof. Base
rechecks the initiating RP session, browser binding and client credential history before committing
the credential. A revoked or removed method counts as history. A session established using Secret
cannot start first-method registration. A successful registration makes the method available for a
subsequent Step-Up ceremony. See
[first Step-Up method registration](../../specs/base-app-first-step-up-method/spec.md).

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

Access owns the App TOTP ceremony and invokes the signed Governance proof API. Governance holds the
credential secret and performs the one-time code and counter checks.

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
writes do not record counts above five. Only `ACTIVE` and `INACTIVE` credentials consume one of the
two enrollment slots. Revoked rows remain visible in app settings so the actor can distinguish
`REVOKED` from `ACTIVE`, but no reactivation action is provided.

Telephone numbers, social identities, and passcodes do not count as step-up evidence. This status
document does not specify their use as sign-in inputs.

Email addresses and telephone numbers are contact identifiers. Contact identifiers are PII used for
notification, reachability, or recovery, and ordinary credential-management flows must preserve at
least one usable contact identifier. This contact-identifier minimum is separate from AAL2
availability: deleting a telephone can violate the contact-identifier minimum even though telephone
is not a step-up method.

## Current route behavior

An authorized Base App or Base Org document navigation that needs step-up receives a same-host 303
redirect to `GET /verification` with the original path as its return target. The GET displays the
start form and performs no writes. Base App selects localized purpose copy from the validated return
path and uses generic copy for unrecognized valid destinations. Scripted requests and service worker
re-fetches receive a plain-text 401 with the RFC 9470 challenge. Both responses use
`Cache-Control: private, no-store`.

Base App and Base Org use `POST /verification` to initiate a Visa pushed authorization request and
`GET /verification/oidc/callback` to consume the result. The authenticated step-up PAR client
assertion includes the expected subject and grant identifier, which Visa checks against the live OP
grant before admitting the ceremony. Access owns the credential ceremony. Governance checks the
signed FAPI ID Token and the current RP session, then stores the reauthentication event in that
cell's `rp_session_step_up_evidences` table. For ordinary Base App success, Visa supplies a fresh
refresh credential for the same live OP grant. Visa stages that credential until its first
successful refresh so a lost exchange response does not invalidate the existing credential. Base
atomically revokes the old RP session and refresh credential and creates a replacement RP session
with a new public ID, the new credential, and the verified authentication and step-up evidence. Base
Org stores the result on its initiating RP session. Evidence is usable on its owning session for 300
seconds from `auth_time`. Base App resets the browser session and clears history on rotation and MFA
challenge sign-out. A same-origin notification requests a reload and history clear in other open
Base App tabs without including credentials or identifiers.

A correlated `access_denied` response closes the pending state and returns the browser to the
original page. Cancellation and failed exchanges preserve the initiating RP session and refresh
credential. The protected operation still requires its own submission.

Base App's `/identity/mfa/challenge` always starts a fresh verification. On success, the RP records
the verified result and revokes the initiating local session and its refresh credential in the same
transaction. The callback clears browser credentials and returns to sign-in. The revoked session
cannot use the result, and subsequent sessions have their own evidence. Cancellation returns to the
challenge page with the current session active.

A browser-binding mismatch or malformed response on a correlated pending request returns 409 and
records a deduplicated rejection audit fact. An explicit Visa code redemption refusal closes the
request as refused. A Visa transport timeout records an indeterminate outcome.

Credential enrollment remains outside this flow. Base App and Base Org Passkey routes and Base App
TOTP routes expose credential inventory. Protected operations behind a self-call must first move
in-request before they can consume RP-local step-up evidence.

The [RP step-up transition inventory](../mermaid/rp-base-step-up-transition-inventory.md) identifies
the writer and the checks at each transition.

## MFA Reset Recovery

MFA reset is not a step-up method and must not bypass step-up. The former Base app/org MFA reset
routes are retired; this repository no longer exposes that account-recovery workflow.

After an approved owner-side credential change leaves no surface-counting credential, Base
recalculates `multi_factor_status_id` to `UNCONFIGURED`. Sensitive RP actions then remain
unavailable until the owner provides a supported credential-enrollment path and Access evidence;
Governance does not substitute a local enrollment flow.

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

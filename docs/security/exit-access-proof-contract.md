# Exit proof exchange with Access

Status: proposed integration contract. Browser login requires the matching Access implementation
and an approved wire contract before activation.

1. Cockpit creates a short-lived verification request for the current withdrawal confirmation and
   binds it to the initiating exit browser. The request identifies the principal and realm,
   withdrawal, purpose `exit`, intended receiver, expiry, and a one-time request identifier.
2. Access performs the passkey ceremony on the credential's existing Access relying-party host.
   The RP ID remains the exact Access origin host. Access owns any email OTP generation and
   verification. Cockpit's email responsibility is delivery.
3. Access submits signed proof to Cockpit following the authenticated
   `/api/v0/client_authentication_proofs` pattern. Cockpit verifies the signer, intended receiver,
   purpose, realm, principal, withdrawal, request binding, and expiry. A normal login or step-up
   proof conveys no exit authority.
4. Cockpit consumes the proof once and issues the exit session in the same transaction. It checks
   current withdrawal state and the access deadline while holding the principal lock. The exit
   session is scoped to its host and its confirmation, and conveys no normal account authority.

Before activation, verify shared signature and key-rotation rules, request lifetime, browser
return binding, atomic consumption, cross-realm rejection, and behavior after account recovery,
termination, or the access deadline. Agree the exact request and response shapes before adding
them to the API. Org session issuance also depends on approval of the Operator persistence model.

An account holder who loses access to all supported authentication methods currently has no
assisted proof route. This needs an operational decision from Access and Governance before rollout.

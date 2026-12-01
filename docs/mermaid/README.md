# Governance Mermaid diagrams

Governance does not maintain Access's provider ceremony diagrams. The Base App and Base Org RP
session lifecycles are Governance-owned and each has an active diagram and transition inventory:

- [Base App RP session lifecycle](rp-base-app-session-lifecycle.mmd)
- [Base App RP session transition inventory](rp-base-app-session-transition-inventory.md)
- [Base App login attempt lifecycle](rp-base-app-login-attempt-lifecycle.mmd)
- [Base App login attempt transition inventory](rp-base-app-login-attempt-transition-inventory.md)
- [Base App and Org pending completion lifecycle](base-sign-in-completion-lifecycle.mmd)
- [Base App and Org pending completion transition inventory](base-sign-in-completion-transition-inventory.md)
- [Base Org RP session lifecycle](rp-base-org-session-lifecycle.mmd)
- [Base Org RP session transition inventory](rp-base-org-session-transition-inventory.md)
- [Base App and Base Org step-up lifecycle](rp-base-step-up-lifecycle.mmd)
- [Base App and Base Org step-up transition inventory](rp-base-step-up-transition-inventory.md)
- [Base App RP passkey enrollment lifecycle](rp-base-app-passkey-enrollment.mmd)
- [Base App RP passkey enrollment transition inventory](rp-base-app-passkey-enrollment-transition-inventory.md)

The APP pending registration lifecycle is an accepted Governance-owned axis (design only, not
implemented; owner items decided 2026-11-15 in its ADR amendment):

- [APP pending registration lifecycle (accepted, not implemented)](app-pending-registration-lifecycle.mmd)
- [APP pending registration transition inventory (accepted, not implemented)](app-pending-registration-transition-inventory.md)

The Client exit credential and export axes are Governance-owned:

- [Client exit session lifecycle](client-exit-session-lifecycle.mmd)
- [Client withdrawal export lifecycle](client-withdrawal-export-lifecycle.mmd)
- [Client exit transition inventory](client-exit-transition-inventory.md)

The Client external identity binding is Governance-owned:

- [Client external identity lifecycle](client-external-identity-lifecycle.mmd)
- [Client external identity transition inventory](client-external-identity-transition-inventory.md)

The Client TOTP credential failure and revocation lifecycle is Governance-owned:

- [Client TOTP credential lifecycle](client-totp-credential-lifecycle.mmd)
- [Client TOTP credential transition inventory](client-totp-credential-transition-inventory.md)

The Base App social link attempt is a Governance-owned axis:

- [Base App social link attempt lifecycle](rp-social-link-attempt-lifecycle.mmd)
- [Base App social link attempt transition inventory](rp-social-link-attempt-transition-inventory.md)

The signed-in first email and TOTP enrollment attempt is a Governance-owned axis:

- [First-method enrollment lifecycle](first-method-enrollment-lifecycle.mmd)
- [First-method enrollment transition inventory](first-method-enrollment-transition-inventory.md)

The 39 visitor and COM diagrams under `archive/visitor-com-retired/` are historical material. They
remain for provenance and do not describe current Governance behavior.

Governance owns RP state and audit records. For a newly accepted Governance-owned state axis,
establish its owner and transition writer from the current decision and implementation, add a
diagram and transition inventory for that axis, and link them from this page. Keep service-owned
Access ceremony axes in Access documentation.

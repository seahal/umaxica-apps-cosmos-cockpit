# Base RP boundary investigations

Open backlog from the 2026-11-21 source review. Each item is scoped for independent
investigation. Existing code and accepted decisions remain the baseline. The
[Governance-issued API token ADR](../../adr/base-api-authority-governance-issued-token.md)
records in-process calls as a possible future decision.

## Governance page relays

- [Account and organization directory self-calls](2026-11-21-base-membership-directory.md)
- [Organization membership reads and decisions](2026-11-21-base-membership-actions.md)
- [Dashboard identity and private Avatar image self-calls](2026-11-21-base-dashboard-avatar.md)
- [Group and Avatar membership self-calls](2026-11-21-base-groups-avatar-memberships.md)
- [Identity standing page self-calls](2026-11-21-base-identity-standing.md)
- [Org IAM grant self-calls](2026-11-21-base-org-iam.md)
- [Org Support directory and session revocation self-calls](2026-11-21-base-org-support.md)
- [Org Enforcement case page and command self-calls](2026-11-21-base-org-enforcement.md)

## Selection, service boundaries and libraries

- [Legacy Switcher and Identity Selection HTTP branches](2026-11-21-base-legacy-selection.md)
- [Base RP boundaries with Visa and Auth](2026-11-21-base-external-auth-boundaries.md)
- [Tech capability checks into Base Org](2026-11-21-base-tech-capability.md)
- [Base authentication and authorization gem boundaries](2026-11-21-base-auth-gem-boundaries.md)

The review found no comparable server-side page relay in the current
[Base Com route block](../../config/routes/base.rb#L225). Browser preference requests
are separate from this inventory. Avatar API routes and adapter methods without a
confirmed Base page caller still need consumer checks before retirement is considered.

Related investigations cover [session credential separation](2026-11-18-base-session-credential-separation.md),
[development ingress](2026-11-18-development-ingress-and-diagnostics.md), and
[Access and Governance data ownership](2026-11-12-access-governance-data-ownership.md).

# Governance In-Request Authorization Without Self HTTP Calls (2026-11-20)

## Status

Accepted (owner, 2026-11-20). Exercises option 5 of
[Base API Authority: Governance-Issued Short-Lived Token](base-api-authority-governance-issued-token.md)
and supersedes that record's decisions 1 to 3 for Base App and Base Org calls. Implementation is
pending; the work items below are the agreed scope, not delivered behavior.

## Context

Cosmos was split into four repositories: Access (Auth and the Visa OpenID Provider), Governance
(Base and Tech browser RPs), Press, and Sphere. The main purpose of the split was to separate the
OpenID Provider from the relying parties. Governance behaves as an RP for authentication and remains
the owner of authorization. Governance will not be split further.

Before the split, Base pages relayed reads, decisions and commands to an "owner" API over HTTPS
(R5-WU12, R5-WU14, R5-WU15). After the split, the caller and the receiver are the same Governance
application. The 2026-11-14 token decision replaced the Access-issued bearer with a
Governance-issued token but kept the HTTP self-calls.

The owner reports that no relayed flow has been confirmed working since the split. The 2026-11-21
source review is consistent with that report:

- Receivers cannot obtain step-up evidence. `AvatarAuthorityApiEndpoint#with_owner_step_up` and
  `#current_step_up_evidence` always raise `AccessOpDataUnavailableError`, so protected IAM, Support
  and Enforcement operations cannot succeed. The browser request already holds the RP session from
  which `StepUpEvidenceResolver` derives that evidence.
- Each relayed page adds a network dependency on Governance itself (timeouts, public-origin routing
  in development) and a second session check, including a second Visa validity check.
- Authorization decisions run in the receiver; the page only relays them through
  `AvatarRemoteResultPolicy`.

Step-up stays as decided in the 2026-11-03 amendment of
[OP, Auth, and RP Authentication Responsibility Separation](op-auth-rp-authentication-responsibility-separation.md):
RP → OP → Auth → OP → RP. The passkey ceremony must run on the Auth FQDN
(`auth.umaxica.app` / `auth.umaxica.org`) because passkeys are bound to that origin as the phishing
countermeasure. Auth success is evidence; Governance still authorizes the operation.

## Decision

1. Governance authorization and the work it authorizes run inside the browser request, using the
   verified RP session of that request. Governance does not call its own HTTP APIs to authorize,
   read or mutate Governance-owned data.
2. Base pages do not use the Governance-issued Base API token. The Base self-call clients and their
   receiving `/api/v0` routes are removed once their callers are replaced.
3. Information that must cross a service boundary moves through the browser (front channel) where
   the protocol allows it. Server-to-server calls are limited to those the OIDC/FAPI protocol with
   Visa requires.
4. Step-up evidence is read from the RP session in the same request. The step-up ceremony itself
   follows the 2026-11-03 amendment and is not changed by this record.
5. Base browser controllers call the existing domain objects directly (for example
   `BaseSwitcherAuthority`, `AccountStandingResolver`, `GroupManagement::*`,
   `OrgIamOwnerMutationOperation`, `EnforcementCase*Operation`) and authorize with the existing
   Action Policy rules. The receiving API controllers are deleted, not wrapped in a new service
   layer; only missing read assembly is extracted into queries or presenters.
6. Controllers whose reads or writes depend on the selected context (Persona, organization, unit,
   Avatar) re-validate the RP session's selection against the actor's current candidates through
   `BaseSwitcherAuthority` on every request, before acting, and refuse when it is no longer a
   candidate. The check is declared per controller through a shared concern; controllers that do not
   use the selected context skip it. This replaces the candidate match the deleted receivers
   performed.
7. Each surface remains its own trust boundary. Moving work in-process does not let one surface use
   another surface's session, principal or authority.

## Work items

Ordered by dependency; each item gets its own scope and acceptance before implementation.

1. Confirm the step-up round trip (Governance → Visa → Auth → Visa → Governance) records
   step-up evidence on the RP session that `StepUpEvidenceResolver` accepts. Mutations that require
   step-up depend on this.
2. Replace read relays with in-request reads: account and organization directory, membership list
   and detail, membership action decisions, dashboard identity and selected Avatar image, Identity
   standing, groups and group Avatar memberships, Org IAM grant reads, Org Support search and detail,
   Org Enforcement case reads.
3. Replace write relays with in-request commands, keeping existing policies, transition owners,
   audit records and transactions: groups and group Avatar memberships, then Org IAM grants and
   Org Enforcement transitions.
4. Org Support session revocation covers only Governance-owned Base RP sessions of the target
   account, executed in-request with step-up and an audit record; the detail page counts those
   sessions. `AuthenticationSessionRevoker` is a stub that always refuses, and
   `RpCellSessionRevoker` handles only one Back-Channel Logout `sid`, so an operator-initiated,
   account-wide revocation operation is new work. Access-owned OP sessions and refresh tokens are
   out of scope and are decided with Access. Revoking RP sessions ends current sign-ins only; the
   account can sign in again through Visa, and stopping the account remains an Enforcement action.
5. Remove the legacy selection branch in `BrowserRpAuthentication#rp_cell_selected_context` and the
   switcher fallbacks once unreachability is confirmed.
6. Remove the Base self-call clients, their receiving routes and `AvatarRemoteResultPolicy`, then
   update affected docs and diagrams. The Base API token issuer and verifier stay while the Tech
   capability check uses them.

Out of scope: the Tech capability check (`TechCapabilityClient` to
`/api/v0/tech-capability-checks`). It crosses from the Tech surface to Base Org authority, needs an
explicit cross-surface abstraction, and is decided separately. Until then it keeps the
Governance-issued token.

Acceptance for the program: a signed-in Base App or Base Org browser completes each replaced read,
and each replaced write that needs step-up after a successful step-up, with no HTTP request from
Governance to itself.

## Contracts to keep

- Realm separation: App sessions authorize only `client` principals and Org sessions only `operator`
  principals, with matching cell, client ID and issuer.
- Revocation: every request reloads the RP session from the writer and refuses revoked bindings,
  disabled principals and expired Visa validity.
- Selected context: request identifiers are matched against the actor's real candidates through
  `BaseSwitcherAuthority` before they become `Actor` context.
- Authorization: the existing Action Policy rules decide, now called from the browser controller.
- Audit: audit rows record the browser request facts directly from the request.
- Caching: authenticated responses stay `no-store`.

## Rejected

- Keep the HTTP self-calls with the Governance-issued token: it adds failure modes without a trust
  boundary, and step-up evidence cannot reach the receiver.
- Forward step-up evidence inside the self-call token: it duplicates the RP session as a second
  credential and keeps the relay.

## Consequences

- No Governance request depends on reaching Governance over the network.
- The relayed `/api/v0` contracts for membership, Avatar, Identity, IAM and Support are retired. No
  working consumer is known after the split; consumers are checked before each removal.
- Protected Org operations remain unavailable until work item 1 is confirmed.

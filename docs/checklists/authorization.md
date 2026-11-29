# Authorization

Applies to protected operations on each independently scoped surface.

- AUTHZ-1: Server-side authorization protects mutations regardless of hidden or disabled UI
  controls.
- AUTHZ-2: Resource lookup and authorization preserve the surface, actor and owning organization; an
  identifier from another organization does not gain access through a nested route.
- AUTHZ-3: Published private mutation stubs retain authorization before their response. Existing
  justified association-scoping exceptions remain explicit and bounded.
- AUTHZ-4: A step-up result authorizes only an operation whose explicit purpose, actor, resource,
  tenant, session, transaction, freshness and method requirements it satisfies; an AAL label alone
  does not authorize an operation.
- AUTHZ-5: A Tech `tech.access` grant is issued only by an Operator holding `iam.capability.read`,
  `iam.capability.grant` and their own currently valid `tech.access`, with Step-Up, a reason code
  and an audit record. Self-grant is refused, and validity is finite and at most 366 days.
- AUTHZ-6: Base owner-page relays forward GET and HEAD through the owner's read operation; HEAD
  never selects a POST operation. Owner authorization and refusal responses remain enforced.

Sources: [Action Policy conventions](../security/action-policy-conventions.md),
[Tech and Palm participation](../../adr/tech-and-palm-browser-rp-participation.md),
[authentication contract](../../.agents/harnesses/rules/generic/authentication-boundaries.mdc).
Owner query mechanics are described in [owner record lookups](../security/owner-record-lookups.md).
These are required behaviors; their presence is not evidence of execution.

- AUTHZ-7: Org legacy organization invitations never infer a Bureau, Unit, Membership or Ownership
  from a legacy organization reference. Until an accepted target and authority migration exists,
  issuance and acceptance refuse without creating principals, memberships or consuming invitations.
  Existing-user participation requires its own authenticated contract. See
  [legacy org invitation admission hold](../architecture/persona-organization-authority.md#legacy-org-invitation-admission-hold).
- AUTHZ-8: Base App and Base Org redirect authorized document navigations that need step-up to the
  same-host verification entry with the original request path. The entry GET performs no writes.
  Scripted requests and service worker re-fetches receive the plain-text RFC 9470 challenge.
  Resource lookup and authorization precede the step-up response. See the accepted
  [OP-mediated step-up spec](../../specs/op-mediated-step-up/spec.md).

- AUTHZ-9: Base App permits a Normal client to enroll a first passkey, email or TOTP only from an
  eligible session without credential history. The credential writer rechecks eligibility under the
  client lock. Once one method commits, another pending first enrollment cannot add a second method.
  See the [first-method specification](../../specs/base-app-first-step-up-method/spec.md).
- AUTHZ-10: The App credential authority includes available credential methods in its signed step-up
  account status. Access intersects those methods with its ceremony policy, and credential
  operations recheck current ownership and eligibility. Step-up email transport failures return HTTP
  503 with `temporarily_unavailable` and log only the error class.

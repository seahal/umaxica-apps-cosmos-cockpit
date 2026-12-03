# Record existence in authorization responses

Status: Deferred for an owner decision. Static review on 2026-11-18.

## Observed behavior

- An authenticated Base ORG operator without Support account-read permission receives different
  outcomes for a missing Client and an existing Client outside their authority. The owner looks up
  the public ID before evaluating the policy and maps the two failures to 404 and 403. The browser
  relay preserves that distinction. IAM grant detail has the same lookup order.
  [Support owner](../../app/controllers/base/org/api/v0/support/accounts_controller.rb#L54),
  [IAM owner](../../app/controllers/base/org/api/v0/iam/grants_controller.rb#L51),
  [owner response handling](../../app/controllers/concerns/org_admin_relay.rb#L20).
- The APP and ORG membership directories look up the organization globally and the individual
  membership through that organization. A missing object and a policy refusal have different
  outcomes. The decision endpoint can also return a successful response containing a negative
  decision for an existing object. This permits recognition of a candidate reference by an
  authenticated caller. The review found no disclosure of the record body or unauthorized mutation
  through these branches.
  [APP directory](../../app/controllers/base/app/api/v0/membership/directory_controller.rb#L63),
  [ORG directory](../../app/controllers/base/org/api/v0/membership/directory_controller.rb#L63),
  [membership policy](../../app/policies/organization_membership_policy.rb#L33).
- The APP avatar group detail also searches globally before policy evaluation. A caller with a valid
  session and selected persona can distinguish a known but inaccessible group from a missing one.
  The reference is a 21-character random public ID. The distinction matters when the caller already
  has a candidate, even though the review did not demonstrate blind discovery of IDs.
  [Group lookup](../../app/controllers/base/app/api/v0/avatar/groups_controller.rb#L94),
  [detail authorization](../../app/controllers/base/app/api/v0/avatar/groups_controller.rb#L45),
  [public ID generation](../../app/models/concerns/public_id.rb#L16).

## Existing ownership checks

The self-service passkey lookup starts from the current Client's active credentials. Reading a
selected avatar image requires a verified caller, an actor-selectable context, and the avatar policy
before storage is read. Administrative capability checks query current operator eligibility and
in-force grants. IAM additionally checks the delegated capability and refuses self-grants. These
checks limit the impact established by this review to information about existence.
[Passkeys](../../app/controllers/base/app/identity/passkeys_controller.rb#L17),
[actor selection](../../app/controllers/concerns/avatar_authority_api_endpoint.rb#L73),
[image read](../../app/controllers/base/app/api/v0/avatar/selected_images_controller.rb#L34),
[operator capabilities](../../app/models/operator.rb#L302),
[grant policy](../../app/policies/operator_capability_grant_policy.rb#L23).

## Decisions

- Determine which candidate identifiers have confidential existence and which callers can already
  learn them. For those requiring concealment, select an authorized relation or a capability check
  before lookup, and agree on the response for an inaccessible or absent record at both owner and
  browser boundaries. Preserve the documented access of authorized operators.
- If response equivalence becomes a requirement, verify status, redirect, rendered message and
  response length with disposable fixtures. Response timing, practical enumeration rates and effects
  on invitation codes, API keys and payment data were unmeasured. Current source rejects production
  boot, so the review establishes no public deployment exposure.
  [Authorization checklist](../checklists/authorization.md),
  [boot guard](../../config/application.rb#L18).

# Base App organization and membership pages

Status: implementing

The user requested a recognizable organization page and working membership list, detail, creation
and editing. This change applies to the Base App browser surface only.

- AC-1: Organization list and detail show the stored organization name.
- AC-2: The membership list and detail show the organization and unit without a Governance
  self-call. The current membership read policy remains in force, including nested organization
  scoping.
- AC-3: Authorized users can create and edit memberships. Open pending a decision on who may grant
  membership to whom and which existing membership fields can be changed. Existing membership checks
  were used for non-mutating placeholders and do not define a safe grant operation. Until that
  decision, do not advertise the placeholder actions in the browser.

No database schema, Base Org behavior, or machine-facing API contract is changed. Verify
browser-facing props, direct and foreign nested reads, no-store behavior and no outbound connection
in the focused Rails integration tests.

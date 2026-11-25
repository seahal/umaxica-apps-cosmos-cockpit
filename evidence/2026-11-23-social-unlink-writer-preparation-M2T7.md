# Social unlink writer preparation

Verified against HEAD `ee7adee90d120666a83dc8d20065fa5b27773aa0` with uncommitted changes.
Rails tests used an isolated PostgreSQL 18.7 container prepared with `db:create` and
`db:test:prepare`.

- The inventory and removal policy tests passed with 10 tests and 62 assertions. The first
  iteration applied the Access capability table to the general inventory and changed an existing
  social removal guard. The final iteration limits the new classification to the App passkey
  removal inventory path and preserves the general inventory contract.
- The external identity and Step-Up resolver tests passed with 13 tests and 58 assertions. New
  assertions cover the provider-revoked to user-unlinked transition and refusal of an outer
  transaction. They do not prove a successful commit through the unlink operation.
- The Access source contains Google and Apple login middleware gated by configured provider
  credentials. The unavailable Rails fallback alone does not establish that provider sign-in is
  unavailable in a target environment. The settings endpoint still refuses unlink while the
  inventory and writer acceptance criteria are open.

# Base App social link signed exchanges and completion

Governance HEAD was `ee7adee90d120666a83dc8d20065fa5b27773aa0`. Access HEAD was
`72009faeee9c67eb0c73d704cbfe77223377d6f9`. These runs included uncommitted changes in both
repositories. Each Rails test environment used its own disposable PostgreSQL container.
Access database preparation first failed because its test socket lives under `tmp/sock/pg`.
Pointing that directory at the disposable socket allowed migration-based preparation to pass.

- The Governance signed credential API test passed (1 test, 17 assertions). One signed
  admission advanced the attempt, replay and a foreign Client were refused, and the identical
  candidate returned one result reference without activating a credential.
- The Governance completion, attempt, issuer, and controller tests passed (8 tests,
  110 assertions). A real principal binding and receipt survived an injected failure of the RP
  acknowledgement. Retrying returned the committed outcome without a second audit or binding.
  A result with a foreign browser binding or reference was refused. The fixed completion GET
  without its initiating browser binding returned 404 with no form and no referrer.
- The Access request JWT, response verifier, and credential API client tests passed
  (12 tests, 48 assertions). Both repositories use the accepted operation-specific claim sets.
- The completion ERB file passed scoped erb_lint. Existing-access-provider sign-in, browser
  handoff, and provider callbacks were not exercised by these tests. Link controls remain hidden.

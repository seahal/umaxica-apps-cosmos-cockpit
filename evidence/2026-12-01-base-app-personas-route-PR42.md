# Base App Persona directory route

HEAD: `987bf8f96c19e28f57c9b928bad0dc4e503b77a0`

The uncommitted change replaces the Base App browser directory at `/accounts` with `/personas` for
list and detail, updates the dashboard and return links, and preserves the same RP ownership and
policy. Base Org and API account routes are unchanged. No data migration is involved. The previous
paths can be restored by reverting the route and callers together.

- `bun run test gait/features/self_service/self_service_pages.test.tsx` passed 28 tests.
- Scoped Ruby syntax and RuboCop checks and `git diff --check` passed. Direct
  `RuntimeRole.route_owner` checks returned the expected Base App and Base Org RP owners.
- Focused `bin/rails test` for personas, selector flow and Base authority routes stopped during boot
  because `PUBLIC_BASE_SERVICE_URL` was missing. No Rails request assertions or deployed browser
  checks ran.

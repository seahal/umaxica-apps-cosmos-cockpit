# Base App organization and membership reads

HEAD: `987bf8f96c19e28f57c9b928bad0dc4e503b77a0`

Scope: uncommitted Base App organization name, membership list and detail changes, related
translations, browser navigation documentation and focused tests. The working tree also contains
unrelated changes that were not part of this verification.

- `bun run test gait/pages/base/app/organizations/membership_pages.test.tsx` passed one rendering
  test for the list, detail and return link.
- Scoped Oxlint passed. Scoped RuboCop corrected layout and passed. `git diff --check` passed.
- `bin/rails test test/controllers/base/app/organizations_controller_test.rb test/controllers/base/app/organizations/memberships_controller_test.rb`
  stopped during boot because the required `PUBLIC_BASE_SERVICE_URL` was missing. The test database
  host `primary` did not resolve in this environment. No Rails assertions ran.
- `bun run check` passed format checking and stopped on lint offenses in unrelated passkey, identity
  and experience files.
- No deployed browser or real RP request was verified. Creation and editing remain open.

# Base App Identity Inertia refactor

HEAD: `966f5044adcab0a4f0080789752f9a8315074938`

The working tree includes uncommitted changes to the Base App Identity controller and page, shared
dashboard renderer, their focused tests, and navigation documentation. Other existing working-tree
edits were left in place.

- Focused Vitest runs for dashboard identity, shared surface pages, and social providers passed all
  11 tests. The Identity case checks section nesting, heading placement, link order, and provider
  status copy.
- Focused Oxlint and RuboCop passed. `git diff --check` passed.
- `bin/rails test test/integration/inertia_page_contract_test.rb` could not boot because the test
  environment did not supply `PUBLIC_BASE_SERVICE_URL`. The updated payload assertions were not
  exercised by Rails.
- No authenticated browser verification or deployment was performed.

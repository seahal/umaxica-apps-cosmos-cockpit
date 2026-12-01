# Base App dashboard Inertia refactor

HEAD: `987bf8f96c19e28f57c9b928bad0dc4e503b77a0`

Verified the uncommitted App dashboard page and payload, shared Persona card extraction, and
dashboard tests on top of the existing working tree. The current App Display preferences route
remains `/identity/experience`; Org retains its existing page and payload.

- The focused dashboard and shared page Vitest run passed all ten tests, including the Persona and
  Avatar rendering and the order and grouping of document destinations.
- Focused TypeScript lint, formatting, Ruby lint, and `git diff --check` passed.
- `bin/rails test test/controllers/base/app/rp_selector_flow_test.rb` could not boot because
  `PUBLIC_BASE_SERVICE_URL` was missing. The updated dashboard response assertions did not run.
- The authenticated production page was not verified. No deployment was performed.

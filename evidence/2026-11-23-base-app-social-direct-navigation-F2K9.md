# Base App direct social provider navigation

Verified against HEAD `ee7adee90d120666a83dc8d20065fa5b27773aa0` with uncommitted changes
copied to a temporary workspace and PostgreSQL 18.7 in a disposable container.

- `bin/rails routes -g "identity/social"` showed Base App provider detail, confirmation and
  DELETE routes at `/identity/social/:id`, constrained to Google and Apple. Base Org retained
  its existing list route.
- The provider controller, identity hub integration and step-up scope tests passed together
  with 23 tests, 690 assertions, zero failures, errors or skips. They checked direct hub
  destinations, the return to the hub, 404 responses for retired App URLs, and the protected
  confirmation submission.
- Scoped RuboCop passed for seven files. Both moved Inertia pages passed the format check.
  Full `bun run check` stopped on the existing formatting issue in `src/inertia/surface.ts`.

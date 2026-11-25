# Base App social unlink unavailable controls

Verified against HEAD `ee7adee90d120666a83dc8d20065fa5b27773aa0` with uncommitted changes.
Rails verification used a temporary workspace and PostgreSQL 18.7 in a disposable container.
`db:create` and `db:test:prepare` prepared the dedicated test databases.

- The final `SocialControllerTest` run passed with 4 tests, 71 assertions, and no failures,
  errors, or skips. It checked Governance props for all three states and the confirmation,
  plus the existing CSRF checks and the 503 response with no binding or audit write.
- `bun run test gait/pages/base/app/identity/social_unlink.test.tsx` passed all four tests.
  An isolated Chromium fixture using the Base App stylesheet passed at 375 and 1280 CSS
  pixels. Both unavailable controls were natively disabled, described by visible text,
  skipped by Tab, and outside any form. Native Apple Full Keyboard Access and a full
  authenticated browser journey were outside this browser check.
- Scoped RuboCop, frontend formatting, and frontend lint passed. The first scoped RuboCop run
  flagged the three Boolean assertions, which were corrected before rerunning the request tests.
  Full `bun run check` stopped at the existing formatting issue in `src/inertia/surface.ts`.

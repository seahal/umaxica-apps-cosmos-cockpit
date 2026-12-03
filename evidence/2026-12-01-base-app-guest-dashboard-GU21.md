# Base App guest dashboard verification

HEAD: `987bf8f96c19e28f57c9b928bad0dc4e503b77a0`.

The checkout already contained the uncommitted Experience cutover. This change adds the Base App
guest dashboard, reuses guest admission, and assigns the controller to the App RP cell. The existing
signed-out landing and Experience routes are unchanged.

- `direnv exec . env RAILS_ENV=test bin/rails routes -g '^base_app_guest$'` registered `GET /guest`
  as `base/app/guests#show`.
- `bun vitest run gait/features/landing/root_landing.test.tsx` passed all eight shared landing
  tests.
- `bin/rubocop app/controllers/base/app/guests_controller.rb --cache false` passed.
- Ruby syntax checks and `git diff --check` passed.
- The Experience integration and runtime ownership tests did not run. The Rails test process could
  not acquire the shared test database lock, including on retry. No database lock was overridden.

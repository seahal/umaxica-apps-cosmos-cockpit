# Follow-ups after restoring Base App identity registration

Status: ready for implementation (Codex). Date: 2026-12-01. Prior work: `966f5044a` (session
sign-out confirmation), `987bf8f96` (Secret management),
`evidence/2026-12-01-identity-registration-K4Q7.md`,
`plans/2026-12-01-restore-base-app-identity-registration-ticket.md`.

Follow the rule index in `AGENTS.md` and load every applicable rule before editing. Do one item per
commit with its own focused tests, and record results in a new
`evidence/2026-12-XX-<topic>-XXXX.md`. Do items A–C in this repository. Item D only produces a
cross-repository plan; do not edit other repositories.

## A. Convert the Secret rename test to the RP Step-Up path

Observed: the old JWT-based rename HTTP test expects 503 but now receives 401 before the mutation.

Do: rewrite it to authenticate through the current RP session and complete RP Step-Up with
`BaseAppSecretManagement::SCOPE`, as other Step-Up integration tests do. Cover: no Step-Up
(rejected, no outbox/no rename), wrong scope (rejected), valid Step-Up (renamed), invalid name
(422). Delete JWT-only assertions instead of keeping both styles
(`generic/no-compatibility-layer.mdc`). Avoid test-only code.

## B. Fix the three unrelated Rails regressions

From the broader run (232 tests, 3 failures):

1. and 2. Two Org operator mutations return 503.
2. Base App birthdate-cancellation redirect expectation misses the existing scope query parameter.

Do: for each failure, decide whether the code or the test is wrong against current accepted
ADRs/specs, and fix that side. Do not hide 503 by stubbing feature flags in a way that does not
reflect production; if a flag must be set, set it the way the other tests for that surface do.
Report each root cause.

## C. Make `bun run check` green

Observed: lint/type failures in PasskeyShow and in the Experience and withdrawal pages. Also make
whole-repo `bin/rubocop` green for files changed in this cycle.

Do: fix real type and lint errors without disabling rules or adding `any`/`@ts-ignore`. Do not
change behavior. If a fix needs a behavior decision, stop and report it.

## D. Plan telephone registration and Google/Apple linking through Access (plan only)

Accepted decision:
`specs/op-mediated-step-up/contracts/contact-registration-rp-migration-proposal.md` (2026-11-13
supersession) makes Access the owner of contact proof (telephone OTP). Social linking already has a
Cockpit handoff (`Identity::Social::{Starts,Preparations,Completions}Controller`), gated by Flipper
`base_app_google_link_available` / `base_app_apple_link_available` (fail-closed).

Do: write `plans/2026-12-XX-access-contact-and-social-link-plan.md` that states, for each of
telephone registration, telephone unlink, Google link and Apple link:

- the Cockpit side that already exists and what is missing (routes, controller, Inertia page,
  handoff props);
- the Access side contract required (endpoints, request/response, state, Step-Up scope, rate
  limits);
- operator steps (provider credentials, redirect URIs, flag enablement order: staging first);
- the tests and checklist items that prove it. Keep
  `TelephonesController#new/create/edit/update/destroy` unavailable until the Access contract
  exists.

## Verification

Focused `bin/rails test <files>`, then the broader Rails run that reported 232 tests;
`bun run check`; `bin/rubocop`; `bundle exec erb_lint --lint-all`. Report anything still red, with
its reason.

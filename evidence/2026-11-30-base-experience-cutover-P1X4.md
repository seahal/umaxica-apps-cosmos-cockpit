# Base Experience cutover verification

Governance HEAD was `f5584d1eff0d723117353e2ea97db59dc0e215e8`. Verification used the uncommitted
Phase 1 changes and local test services. Snapshot signing tests used disposable RSA keys supplied to
the process. No deployment or live data migration was performed.

## Acceptance evidence

- The final focused `bin/rails test` run passed 216 tests and 4,215 assertions. Its files cover the
  Base cutover, regional context, CSRF, chrome, Inertia, option localization, browser API, email
  unsubscribe, Base sign entry and sign-out, OpenAPI response contracts, realm route coverage, and
  the snapshot codec and Tech reader.
- The post-fix database model contract run passed 22 tests and 76 assertions. The request rerun for
  Base cutover, App and Org account ownership, and read-only navigation passed 16 tests and 246
  assertions. The latter rerun includes the final record presence validations.
- The focused route and runtime role matrix passed 10 tests and 488 assertions. The wider route
  cohort reproduced existing root, Avatar, and Exit failures in an unchanged HEAD export.
- All five additive migrations applied to the local test databases and generated matching schema
  deltas from paired Rails dumps in disposable databases. Rolled-back checks verified database
  ownership, wrong-host rejection, expiry equality, and reference invalidation.
- [Snapshot reader evidence](2026-11-30-display-snapshot-readers-S8M2.md) records verified Access
  and Sphere rendering and cross-repository signature interoperability.
- `bun run openapi:lint`, `bun run openapi:bundle`, and `bun run openapi:verify` passed. The changed
  frontend tests and lint passed. Full `bun run test` passed 554 individual tests and had two
  suite-load failures on unresolved out-of-scope Identity withdrawal imports.

## Repository-wide gates

- Full `bin/rubocop` reported 56 offenses before the last focused fixes. Known repository findings
  include unchanged withdrawal and credential files and two existing offenses in the CSP test. The
  final RuboCop rerun of the last 23 modified Ruby files passed.
- `bundle exec erb_lint --lint-all` passed for 2,883 templates.
- `bun run check` stopped at existing Identity withdrawal imports and an existing `window.confirm`
  lint violation in `PasskeyShow.tsx`.
- `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error` stopped in the gem release
  metadata check before scanning. The bundled scanner without the wrapper's latest-version
  requirement ran and reported five warnings in unchanged withdrawal, enrollment, social link, and
  secret lookup files.
- `bin/rails db:verify_no_schema_drift` stopped at the HMAC definer-role mismatch in
  `test_app_zenith_db`. The Phase 1 migrations make no HMAC or role changes.
- The first full Rails run completed 8,219 tests with 189 failures and 434 errors. It included
  still-present tests for retired paths, plus unrelated missing withdrawal models, root and Exit
  routing, and database constraint failures. The retired-route assertions were subsequently removed
  or migrated to the new contract. The next full run completed 7,997 tests with 152 failures and 115
  errors. It identified remaining Phase 1 model validations and stale lifecycle and display-token
  invariant assertions. The focused post-fix commands above passed those Phase 1 checks. The full
  suite also reported unchanged withdrawal, HMAC, root and Exit, and step-up failures. A full green
  run has not been established.

## Follow-up verification of the corrected worktree

The comparison used the uncommitted worktree and a separate export of unchanged Governance HEAD
`f5584d1eff0d723117353e2ea97db59dc0e215e8`. The export reused the installed dependencies. Static
checks used no production credentials or services.

| Check                                                                   | Corrected worktree                                                                                                  | Unchanged HEAD and classification                                                                                                                                                                                       |
| ----------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `bin/rubocop`                                                           | 55 offenses in 3,083 inspected files                                                                                | 52 matching offenses in 3,056 files. Including the unchanged ignored local planning script in the disposable HEAD export reproduced all 55 offenses in 3,057 files.                                                     |
| `bun run check`                                                         | Formatting passed. Type-aware lint reported 13 errors.                                                              | HEAD stopped at the existing `src/inertia/surface.ts` format error. Running HEAD lint separately reproduced all 13 worktree errors, including unresolved Identity withdrawal imports and the Passkey confirmation lint. |
| `bun run typecheck:verify`, `bun run typecheck`, and `bun run deadcode` | Configuration verification passed. Type checking and dead-code checking reported six unresolved withdrawal imports. | Same outcomes and unresolved imports.                                                                                                                                                                                   |
| `bun run openapi:lint` and `bun run openapi:verify`                     | Passed.                                                                                                             | Both passed.                                                                                                                                                                                                            |
| `bun run test`                                                          | 554 tests passed. Two Identity withdrawal suites failed to load.                                                    | 578 tests passed. The same two suites failed to load, as did an additional existing Inertia entrypoint suite.                                                                                                           |
| `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error`        | The release-metadata check raised `NoMethodError` before scanning.                                                  | Same tooling failure. `bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error` bypassed the wrapper's release lookup and reported the same five warnings on both trees.                                 |

No Phase 1-caused static failure was identified in these comparisons.

### Rails and database comparison

Ran `RAILS_ENV=test bin/rails test` in the worktree and in the unchanged HEAD export using the same
local PostgreSQL test catalog. The runs were serial and used disposable per-realm snapshot keys.
Current seed `29567` completed 8,010 tests and 54,529 assertions with 126 failures and 116 errors.
HEAD completed 8,206 tests and 57,115 assertions with 127 failures and 204 errors.

Of the worktree's 242 failing tests, 233 also failed under the same test names at HEAD. Three more
reproduced at HEAD under their previous test names. These are the Com root entry and root database
checks, and the Base read-only navigation check failing on `GET /`. The two runs also reported the
same unstubbed Visa authorization request in the existing Step-Up intent test.

The six Phase 1 failures were three stale App/Org controller callback expectations, one missing C3
classification for new private Account Experience and Web Push routes, and two legacy writer tests.
The legacy writer still looked up controller constants that Phase 1 removed. The follow-up patch
replaces those lookups with an explicit refusal, retains the existing realm and operation checks,
and leaves the historical records untouched. The new tests check the retired boundary against live
controllers.

Ran `RAILS_ENV=test bin/rails db:verify_no_schema_drift` on both trees. Both stopped at the same
HMAC definer-role mismatch in `test_app_zenith_db`.

### Verification after the follow-up fixes

- The targeted `bin/rails test` run covered the App and Org application controllers, legacy writer
  refusal, Base App Step-Up classification, Experience cutover requests, and lifecycle order. It
  passed 34 tests and 660 assertions.
- Re-ran the entire suite on the fixed worktree with `RAILS_ENV=test bin/rails test --seed 29567`.
  It completed 8,010 tests and 54,896 assertions with 122 failures and 114 errors. The six Phase 1
  failures were absent. All 236 remaining failures reproduced at unchanged HEAD, including the three
  renamed tests identified above. The same-name comparison also matched the failure classes and
  first diagnostic lines after accounting for generated identifiers, request values, and the
  export's filesystem path.
- Full RuboCop still reported the same 55 offenses. The five files in the final Ruby patch passed
  scoped RuboCop. Re-running the Brakeman wrapper still failed in release metadata, and the bundled
  scanner still reported the same five warnings.
- `git diff --check` passed. The follow-up changes did not alter the schema or frontend.

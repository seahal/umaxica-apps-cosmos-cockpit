# Base sign-in completion implementation and verification

Governance HEAD: `f5584d1eff0d723117353e2ea97db59dc0e215e8`. Access HEAD:
`74fb23889174d30fb4ee2c61249a5975f142b777`. Checks included uncommitted Phase 1 and Phase 2 changes
and existing unrelated changes in the respective worktrees. Rails checks used local PostgreSQL test
databases.

## Governance

| Command                                                                                                                                                                                                                                                              | Result                                                                                                                                                                                                                                                                                |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `RAILS_ENV=test bin/rails test test/operations/base_sign_in_completion_writer_test.rb test/operations/base_sign_in_experience_committer_test.rb test/operations/client_registration_start_committer_test.rb test/integration/base_pending_sign_in_admission_test.rb` | 12 tests and 127 assertions passed. Covers App-to-Org and Org-to-App pending Cookie rejection, original browser binding, protected Experience rejection, review staging, exact expiry, repeated expiry and disposition jobs, registration initialization, and preserving later edits. |
| `RAILS_ENV=test bin/rails test test/integration/base_pending_sign_in_admission_test.rb test/unit/security/public_entrypoint_inventory_test.rb`                                                                                                                       | 7 tests, 60 assertions and 1 failure. The inventory reports three existing App registration ceremony entries and the existing client authentication proof endpoint. The route definitions are unchanged from HEAD and none of the pending routes are reported.                        |
| `RAILS_ENV=test bin/rails test test/controllers/base/app/oidc/callbacks_controller_test.rb test/controllers/base/org/oidc/callbacks_controller_test.rb test/operations/base_fapi_login_finalizer_test.rb test/operations/base_fapi_login_exchange_operation_test.rb` | 24 tests and 175 assertions, with 10 errors before the App callback executes. The existing test host double lacks the `exit_service` accessor required by the unchanged hostname registry. The Org and operation cases completed without errors.                                      |
| `RAILS_ENV=test bin/rails zeitwerk:check`                                                                                                                                                                                                                            | Passed.                                                                                                                                                                                                                                                                               |
| `bin/rubocop`                                                                                                                                                                                                                                                        | Final rerun reported 55 findings in 3,117 files. No finding remains in the Phase 2 files. The 55 findings match the Phase 1 baseline set. Scoped lint also passed.                                                                                                                    |
| `bundle exec erb_lint --lint-all`                                                                                                                                                                                                                                    | Passed for 2,883 files.                                                                                                                                                                                                                                                               |
| `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error`                                                                                                                                                                                                     | The wrapper failed in Brakeman's release metadata check with the same exception logged in Phase 1. Running the bundle executable directly produced the same five pre-existing warnings.                                                                                               |
| `bun run check`                                                                                                                                                                                                                                                      | Formatting passed. The type-aware lint stopped at the existing Passkey alert and Identity withdrawal import failures documented in the Phase 1 comparison.                                                                                                                            |
| `bun run test`                                                                                                                                                                                                                                                       | 560 tests passed across 64 suites. The two existing Identity withdrawal suites failed to load for the same missing imports recorded in Phase 1. All six Phase 2 UI tests passed.                                                                                                      |
| `scripts/check-repository-knowledge` and `git diff --check`                                                                                                                                                                                                          | Passed.                                                                                                                                                                                                                                                                               |

## Access

| Command                                                                                                                                                                                                                       | Result                                                                                                                                                                                                                                                                             |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `RAILS_ENV=test bin/rails test test/services/visa/app/oidc_authorization_result_finalizer_test.rb test/controllers/visa/app/oidc/results_controller_test.rb test/controllers/visa/app/sign/in/resolutions_controller_test.rb` | 71 tests and 733 assertions passed. Covers pending reservation without ordinary grants, deadline enforcement, activation proof and replay, and cancellation precedence.                                                                                                            |
| `RAILS_ENV=test bin/rails zeitwerk:check`                                                                                                                                                                                     | Passed.                                                                                                                                                                                                                                                                            |
| `bundle exec erb_lint --lint-all`                                                                                                                                                                                             | Passed for 1,026 templates.                                                                                                                                                                                                                                                        |
| `bun run check`                                                                                                                                                                                                               | Passed, including OpenAPI generation and validation.                                                                                                                                                                                                                               |
| `bin/rubocop`                                                                                                                                                                                                                 | 16 offenses. The isolated unchanged HEAD reproduced the same 16 findings.                                                                                                                                                                                                          |
| `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error`                                                                                                                                                              | Stopped in the Brakeman release metadata check with the same tooling exception as Governance. The direct bundle scan reported zero errors and warnings on both trees.                                                                                                              |
| `bun run test`                                                                                                                                                                                                                | The Rails Chromium leg passed 7 cases and failed 6 on the App email OTP, public Auth and telephone WebAuthn flows. A disposable baseline with the same Phase 1 display changes reproduced the same 7 passes and 6 failures. The coordinated Phase 2 flag was off during both runs. |

## Initial checkpoint before additional approval

At this checkpoint the coordinated rollout flag is off in both applications. The approved
reservation and signed activation receipt can establish Visa's decision. Base ordinary issuance also
requires an ordinary grant identifier and recoverable refresh credentials. The initially approved
activation response carries no such credentials. Completing the request at that checkpoint required
approval of the additional encrypted issuance and one-time Cookie delivery shapes documented in the
Phase 2 specification. The focused tests did not establish the final cross-service issuance
sequence, the Visa Cookie POST, or post-commit Experience failure behavior end to end.

## Approved activation and delivery follow-up

The owner approved the ordinary credential response, encrypted replay receipt and one-time browser
delivery shapes. The follow-up used the same Governance and Access HEADs listed above and included
the uncommitted implementation in both worktrees.

Governance ran these files together with `RAILS_ENV=test bin/rails test` on local PostgreSQL. All 56
tests and 675 assertions passed.

- `test/integration/base_pending_sign_in_completion_test.rb`
- `test/integration/base_pending_sign_in_admission_test.rb`
- `test/integration/base_sign_in_arrival_test.rb`
- `test/operations/base_sign_in_completion_writer_test.rb`
- `test/operations/base_sign_in_experience_committer_test.rb`
- `test/operations/client_registration_start_committer_test.rb`
- `test/operations/base_fapi_login_finalizer_test.rb`
- `test/operations/base_fapi_login_exchange_operation_test.rb`
- `test/controllers/base/app/oidc/callbacks_controller_test.rb`
- `test/controllers/base/org/oidc/callbacks_controller_test.rb`
- `test/adapters/base_fapi_visa_client_test.rb`

The App and Org callbacks issued only the host-only pending Cookie and kept the original Base
deadline even when Visa returned a later expiry. The deadline rollback test reached the exact cutoff
after a provisional write and retained no RP session or receipt. The App and Org completion requests
each exercised the real signed-proof verifier, ordinary ID-token verifier, immutable local deadline
writer, exact Selector persistence, refresh credential storage and browser session install. An
injected lost activation response exercised retry with the same completion reference, and an
injected Experience database failure preserved both the issued RP session and its delivery redirect.
The Access transport was controlled at the boundary in these tests. Separate adapter tests exercised
JSON, DPoP and client assertion encoding for both clients. The App callback host fixture now narrows
its override to the Visa host and preserves the remaining configured host values. The related legacy
callback cohort passed.

Governance repeated `bin/rubocop`, `bundle exec erb_lint --lint-all`,
`bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error`, `bun run check` and
`bun run test`. RuboCop reported the same 55 pre-existing findings. All 2,883 ERB files passed. The
Brakeman wrapper reached the same release metadata exception, and the direct bundle scan reported
the same five pre-existing warnings. Bun check stopped at the same lint failures. Bun test passed
560 tests, with the same two suites blocked by unresolved withdrawal imports.

Additional Governance checks:

- `RAILS_ENV=test bin/rails test test/integration/base_experience_cutover_test.rb test/integration/routes/base_experience_route_contract_test.rb test/integration/tech_display_snapshot_test.rb test/lib/display_snapshot_codec_test.rb`
  passed 23 tests and 517 assertions with independent disposable RSA keys scoped to the test
  process. The first run lacked the Com signing key and stopped in the Phase 1 signing adapter.
- `bun run test gait/features/sign_in_completion gait/features/experience` passed all 13 tests.
- `RAILS_ENV=test bin/rails zeitwerk:check`, scoped RuboCop, and `git diff --check` passed.

### Access follow-up

Ran the following files together with `RAILS_ENV=test PARALLEL_WORKERS=1 bin/rails test`. The
expanded run completed 102 tests and 993 assertions. It reported one failure and zero errors. The
failure is the closed DefaultNoStore inventory's existing omission of the unchanged Auth App
registration email and TOTP controllers. Re-running
`test/security/invariants/default_no_store_policy_invariant_test.rb` alone on a disposable Access
HEAD export with the Phase 1 display changes reproduced the same failure (7 tests, 12 assertions,
one failure). The phase-specific no-store and browser CSRF tests passed.

- `test/services/visa/app/oidc_authorization_result_finalizer_test.rb`
- `test/controllers/visa/app/oidc/results_controller_test.rb`
- `test/controllers/visa/app/sign/in/resolutions_controller_test.rb`
- `test/concurrency/base_sign_in_reservation_race_test.rb`
- `test/concurrency/oidc_code_redemption_concurrency_test.rb`
- `test/operations/op_authority_stop_committer_test.rb`
- `test/security/invariants/op_authority_stop_single_writer_invariant_test.rb`
- `test/security/invariants/default_no_store_policy_invariant_test.rb`
- `test/controllers/security/csrf_route_coverage_test.rb`

The access-side request exercises the signed client assertion and DPoP proof, rejects a different
sender, and returns ordinary credentials on POST. The status GET returns only the durable decision.
The App and Org browser routes required the original browser session and a real forgery-protection
token. GET did not consume delivery or set ordinary cookies. The authorized POST consumed delivery,
emitted Visa cookies, and redirected to the configured realm's Base arrival. Replay was refused. The
concurrency test observed a separate PostgreSQL connection waiting on the subject lock before
cancellation committed. Independent expiry cases preserved an acknowledged Base session, compensated
an exact activated root once, and acknowledged expiry without an activation.

Final Access `bin/rubocop` reported the same 16 pre-existing offenses.
`bundle exec erb_lint --lint-all` passed 1,027 templates, and the exact
`bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error` passed with zero warnings.
`bun run check` passed. `bun run test` reproduced the same 7 passes and six existing browser
failures as the Phase 1-preserving comparison.

## Acceptance boundaries

| Criterion | Verification                                                                                                                                                                                                                                                                                                                                   |
| --------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| AC-1      | The Base callback installs only pending authority. Real Base requests reject the protected Experience route and redirect dashboard navigation to sign-in. Visa's reservation tests assert that the pending result has neither an ordinary code nor a root session.                                                                             |
| AC-2      | The Base writer tests the ticks before, at and after the database deadline. The Base callback keeps the earlier original deadline, and App and Org reject each other's pending cookies. Visa's tests check the admission count at the deadline and require the original browser for delivery.                                                  |
| AC-3      | Owner tests exercise the subject-lock decision, idempotent activation and expiry, and the Base terminal receipt. The browser delivery test rejects reuse after POST.                                                                                                                                                                           |
| AC-4      | The Experience test exercises the real App registration receipt, original browser initialization, mismatched origin, and replay after manual edits. Org explicit difference review preserves a newer account edit.                                                                                                                             |
| AC-5      | The Base callback skips empty review. The review request and writer tests cover staging. Real completion refuses a removed membership before activation and writes the exact eligible realm-local Selector context. Tests preserve Browser Experience.                                                                                         |
| AC-6      | The Base finalization request simulates lost activation response and post-commit Experience write failure. Visa compensation tests require an expired Base receipt and preserve a committed decision.                                                                                                                                          |
| AC-7      | Both realm callback, request, delivery, and persistence cohorts and the Phase 1 regression and UI checks are recorded here. Governance and Access request suites exercise their respective sides with controlled transport at the inter-service boundary. A browser run against two live Phase 2 services was outside this local verification. |

## Two-service Chromium journey

Governance HEAD `f5584d1eff0d723117353e2ea97db59dc0e215e8` and Access HEAD
`74fb23889174d30fb4ee2c61249a5975f142b777` were tested with their uncommitted Phase 1 and Phase 2
changes. This supersedes the earlier limitation about a live two-service run.

Both Rails browser E2E launchers ran concurrently in `RAILS_ENV=test` on distinct loopback ports.
Both verified 31 live pools against their configured test DBs. A temporary HTTPS proxy mapped only
the registered local Base, Visa and Auth origins. The Phase 2 flag was enabled only in each
launcher's process-local Flipper adapter. Chromium used separate App and Org contexts and virtual
passkeys. The established Access E2E credential-authority and Turnstile fixtures supplied synthetic
responses. The actual Auth browser ceremony, Visa and Base controllers, FAPI requests, DPoP, JWT
verification, PostgreSQL writes, and browser Cookie handling ran through the two applications. The
test did not assess an external credential authority.

| Observed step                   | App                                                                                                                  | Org                                                                       |
| ------------------------------- | -------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------- |
| Base sign-in and Auth passkey   | Base POST 303, PAR 201, Auth passkey verification 303                                                                | Same                                                                      |
| Visa result and Base callback   | Pending result redeemed, review GET 200                                                                              | Same                                                                      |
| Experience and initial Selector | Adopted Browser theme, submitted review and selected Avatar context                                                  | Adopted Browser theme, submitted review and selected organization context |
| Base confirmation               | Visa activation and committed disposition 200, followed by the Inertia location response (409)                       | Same                                                                      |
| Visa Cookie and Base return     | Delivery GET 200, browser POST 303, Visa access and refresh Cookies appeared, Base arrival resolved to dashboard 200 | Same                                                                      |
| Reuse and durable state         | Delivery URL revisit 403, one Visa consumption, selected completed Base session                                      | Same                                                                      |

The disposable accounts started with a light Account theme and dark Browser theme. After the run the
Account theme was dark and the Browser theme remained dark for both realms. Each Visa delivery was
consumed in exactly one database row. No Cookie values, credentials, or delivery locators were
retained in this evidence.

The first browser runs exposed a Phase 2 routing defect. Ordinary PAR created the `authentication`
intent, while Visa's pending cutover matched only `sign_in`. Access now matches both ordinary
sign-in intents for the registered realm-local Base client and keeps step-up outside the path. The
focused regression exercised the actual `authentication` intent for App and Org. From Access,
`RAILS_ENV=test PARALLEL_WORKERS=1 bin/rails test test/services/visa/app/oidc_authorization_result_finalizer_test.rb`
passed 60 tests and 720 assertions. Scoped RuboCop passed on the finalizer and its test. The
Chromium journey was rerun after this fix. The local setup also required pinning the Governance App
test public key in Access and matching the fake App credential epoch in the disposable Governance
account. Those changes were test fixtures and process configuration.

Both Rails launchers and the loopback proxy were stopped after verification. The launchers cleaned
their isolated Valkey namespaces, and the temporary TLS private key and virtual-passkey fixture
files were removed. No persistent rollout flag changed.

## Full suite and static recheck after the Chromium fix

Rechecked Governance HEAD `f5584d1eff0d723117353e2ea97db59dc0e215e8` and Access HEAD
`74fb23889174d30fb4ee2c61249a5975f142b777` with their final uncommitted worktrees, including the
Visa ordinary PAR intent fix. The two applications ran serially against their configured local
PostgreSQL test catalogs with independent ephemeral Display Snapshot keys. Full non-system commands
used `RAILS_ENV=test bin/rails test --seed 29567` with 12 workers. Governance has no Rails system
tests. Access system checks use
`RAILS_ENV=test PARALLEL_WORKERS=1 PLAYWRIGHT_CLI_EXECUTABLE_PATH=./node_modules/.bin/playwright bin/rails test:system`.

The first Governance run completed 8,048 tests and 54,885 assertions with 128 failures and 114
errors. Of the 242 distinct failures, 236 matched the corrected Phase 1 suite by test name. The new
Step-Up classification failure was resolved by recording the private App arrival route as C3 because
it only continues an established session. The sign-in CSRF guard had an order-sensitive test setup.
It now enables protection on the actual sign-in controller under test and uses its registered HTTPS
origin. Four Jump tests had a different response after an unrelated lockfile update from JWT 3.3.0
to 3.3.1. The new gem raises `JWT::InvalidPayload` for null and string `exp` and `nbf` claims. The
Jump verifier and those tests were unchanged.

The first Access run completed 6,196 tests and 42,687 assertions with 89 failures and 29 errors.
Phase 2 findings led to model validations for the approved non-null and bounded fields, exact
realm-local table mapping exceptions, page title and metadata declarations, and updates to the DBSC
and registered-redirect inventories. The migrations and approved persistence shapes remain
unchanged.

The preceding live browser run had left disposable test rows in the ordinary test catalogs. Early
single-process reruns encountered foreign keys while reloading fixtures. Cleanup was narrowed to the
synthetic browser subjects, their creation window, and the relevant verified test databases. Removed
four Account Experience rows and four Visa reservations with their dependent Phase 2 records, three
DBSC challenges and four OAuth grants from that run.

| Static check                                                     | Governance                                                                                                                                                                                                                                         | Access                                                                                                                      |
| ---------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| `bin/rubocop`                                                    | 55 existing findings, same normalized signatures as the prior baseline.                                                                                                                                                                            | 16 existing findings, same normalized signatures as the Access baseline.                                                    |
| `bundle exec erb_lint --lint-all`                                | Passed, 2,883 files.                                                                                                                                                                                                                               | Passed, 1,027 files.                                                                                                        |
| `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error` | The initial wrapper hit the release metadata `NoMethodError`. Both the direct scan and a wrapper rerun with release metadata access completed with the same five existing warnings.                                                                | Passed with zero warnings on the rerun. An initial release metadata lookup stopped before scanning.                         |
| `bun run check`                                                  | Formatting passed, then type-aware lint stopped at the same 13 existing findings. The independent typecheck and deadcode commands still reported the withdrawn Identity page imports. Typecheck scope verification and both OpenAPI checks passed. | Passed after rerunning with Access write access for the OpenAPI bundle step. The initial read-only run encountered `EROFS`. |

After the verification changes, Access ran 6,202 tests and 42,722 assertions with 76 failures and 29
errors. All 13 directly attributable failures disappeared. The order-sensitive fixture failures from
the initial system-test setup were also cleared. Access then passed all seven Rails system tests
with 97 assertions.

Governance's second full run completed 8,048 tests and 55,267 assertions with 127 failures and 115
errors. It confirmed the Step-Up inventory fix. The four Jump failures were reproduced with the
current lockfile in a disposable Governance HEAD export. The final CSRF setup uses the concrete
controller's inherited Rails setting setter and restores its previous value. After that adjustment,
a six-file cohort ran 23 tests and 621 assertions. The repaired cases passed. The cohort's two
remaining neutral-entry failures were also present before Phase 2.

The cleaned Access comparison used a disposable HEAD export with the existing Phase 1 presentation
changes and no Phase 2 code. It ran 6,158 tests and 42,373 assertions with 76 failures and 29
errors. All 105 failing test names in the final Access worktree reproduced in that comparison. The
earlier comparison attempts that stopped in fixture foreign keys were excluded from attribution.

The second Governance full run had 240 baseline matches by test name, consisting of the 236
corrected Phase 1 failures and the four current-lockfile Jump failures. The two unmatched results
were the test setup for the neutral sign-in CSRF case and a one-off HTTP 503 from the text health
probe. The health case passed in the initial full run and in the later dedicated health run (10
tests, 60 assertions). The health implementation was unchanged in this work. The final three-case
recheck passed 410 assertions. It selected the neutral sign-in CSRF case, App Step-Up
classification, and the text probe from `test/integration/routes/neutral_rp_entry_contract_test.rb`,
`test/integration/base_app_step_up_classification_test.rb`, and
`test/contracts/openapi_health_contract_test.rb` with `--seed 29567`. No Phase 2-caused failure
remained in the rechecked areas. Neither worktree's full Rails suite nor Governance's full static
gate was green because of the baseline findings above.

### Governance full rerun after the final CSRF test correction

Governance HEAD was `f5584d1eff0d723117353e2ea97db59dc0e215e8`. The tested worktree included
uncommitted Phase 1 and Phase 2 changes and the final CSRF test setup correction. Ran
`RAILS_ENV=test PARALLEL_WORKERS=12 bin/rails test --seed 29567` with the local test services and
disposable per-realm snapshot signing keys. The suite completed in 273.83 seconds with 8,048 tests,
55,276 assertions, 127 failures, 114 errors, and no skips. The corrected neutral-entry CSRF case
passed in the full run. The text health probe contract also passed, so the earlier HTTP 503 did not
recur in this run.

The disposable HEAD export ran the same Rails command, seed, worker count, and test service
configuration with the worktree's lockfile but without its application or test changes. It completed
8,206 tests and 57,112 assertions with 131 failures, 204 errors, and no skips. Of the 241 current
failing tests, 236 also failed by the same name at HEAD, including the four JWT claim cases. Three
more matched under their previous names (the Com root entry, Com root database access, and Base
read-only navigation cases). The current Step-Up case with an unstubbed Visa PAR request did not
fail in this HEAD run, but reproduced in the earlier Phase 1 baseline comparison documented in
`2026-11-30-base-experience-cutover-P1X4.md`.

The sole remaining unmatched failure was
`RpCellSessionRevokerConcurrencyTest#test_a_concurrent_JTI_winner_for_another_sid_returns_conflict_after_the_losing_anchor_rolls_back`.
One contender returned `ActiveRecord::RecordInvalid` instead of the expected conflict. Dedicated
reruns using
`RAILS_ENV=test PARALLEL_WORKERS=1 bin/rails test test/operations/rp_cell_session_revoker_concurrency_test.rb --seed 29567`
passed in both trees (one test and six assertions each). The test, revocation operation, and receipt
model are unchanged. The existing operation rescues a unique-index violation, while the existing
receipt uniqueness validation can also reject the losing create before insertion. That is consistent
with the observed exception but was not reproduced in the comparison. The result is classified as
intermittent, with no confirmed Phase 2 attribution. The full suite remains non-green.

### Browser settings CSRF follow-up

Governance HEAD `f5584d1eff0d723117353e2ea97db59dc0e215e8` with the uncommitted Phase 1 and Phase 2
worktree was tested. The running development server had recorded 14 HTTP 422 settings mutations with
`security.csrf.request_blocked` and browser `Sec-Fetch-Site: same-origin`. A direct Chromium control
submitted the page's CSRF header and a session Cookie. It reached the controller, then returned HTTP
500 because the development server did not have the realm-specific Display Snapshot signing key.
Checks of the running process found neither those key variables nor `TRUSTED_PROXIES` configured.

The isolated Chromium comparison used the Rails E2E server with CSRF enabled, verified test
databases, all three Base availability flags in process-local memory, and disposable realm signing
keys. A loopback HTTPS proxy passed the external host but deliberately reported the scheme as HTTP
in the negative control. The positive control reported HTTPS. No token or Cookie value was printed
or retained in evidence.

| Browser operation      | App       | Com       | Org       |
| ---------------------- | --------- | --------- | --------- |
| Guest language save    | 422 → 303 | 422 → 303 | 422 → 303 |
| Guest Experience reset | 422 → 303 | 422 → 303 | 422 → 303 |
| Browser Consent save   | 422 → 303 | 422 → 303 | 422 → 303 |
| Browser Consent reset  | 422 → 303 | 422 → 303 | 422 → 303 |
| Browser Affinity reset | 422 → 303 | 422 → 303 | 422 → 303 |

In all 30 requests the CSRF header matched the current page's meta tag, the session Cookie was
present, and the browser Origin matched its address bar. Changing only the proxy's reported scheme
flipped all 15 outcomes. Rails rejects an Origin that differs from its reconstructed base URL before
token verification. This establishes an origin mismatch for the controlled 422 reproduction, not
missing token delivery or a token-to-session mismatch. The connector headers from the user's earlier
external requests were not captured.

The checkout's untracked development configuration now supplies exact IPv4 loopback proxy trust and
three distinct local RSA key pairs. `bash -n .envrc.local` and a `direnv exec` check of the peer
setting and all three matching key pairs passed. Existing processes do not inherit these changes
until restarted. The existing development launcher and external tunnel were not restarted or
revalidated. Authenticated App and Org settings were not exercised in this Chromium follow-up. No
Rails CSRF policy, application route, or account data was changed.

The focused Rails companion check
(`RAILS_ENV=test PARALLEL_WORKERS=1 bin/rails test test/integration/base_experience_cutover_test.rb --seed 29567`)
passed 12 tests and 92 assertions with no failures, errors, or skips. It covers App and Org
signed-in admission and notification persistence, CSRF refusal precedence, and Com's lack of
identity routes. This is integration coverage, not a substitute for signed-in Chromium verification.

### Development restart and original tunnel verification

Governance HEAD `f5584d1eff0d723117353e2ea97db59dc0e215e8` was restarted with the existing
uncommitted worktree using `direnv exec . env SKIP_DB_PREPARE=1 bin/dev`. Only Governance's Foreman
process was replaced. Access, the tunnel connectors, and the development databases were left
running. The new Puma listener answered on port 3020. Public GET requests to the three original
HTTPS hosts appeared in this checkout's development access log under the corresponding Base
controllers.

Fresh Chromium contexts with normal certificate validation drove the original tunnel. Guest language
save, Guest Experience reset, Browser Consent save and reset, and Browser Affinity reset returned
HTTP 303 on each of App, Com, and Org (15 of 15 mutations), with no HTTP 422 or 500. Every mutation
sent the current page's CSRF header and a session Cookie. The matched development access log
confirmed the writes reached the restarted server. No CSRF behavior was changed.

The user operated an already signed-in Base App browser on the original tunnel. The restarted Rails
access log recorded HTTP 303 for Account Experience saves (calendar, currency, theme, and language)
and Account Experience reset. No HTTP 422 or 500 was observed for those mutations. The user deferred
the signed-in Org check because they could not access that surface. Org's guest and browser settings
were verified above. No additional code or configuration change was needed during this restart
verification.

### Phase 2 review follow-up

Governance HEAD `f5584d1eff0d723117353e2ea97db59dc0e215e8` and Access HEAD
`74fb23889174d30fb4ee2c61249a5975f142b777` were tested with their uncommitted worktrees. No schema,
feature flag, or session capacity changed.

- App and Org frozen callback requests return the ordinary fixed 403 response. Both attempt
  sender-bound Visa cancellation. The tests verify that a transport outage preserves the refusal and
  does not admit Base pending state.
- The Base request tests deterministically advance the Base revision while DELETE awaits Visa, then
  verify convergence. Separate POST tests verify cancellation based on the matched activation
  response. In both realms, cancellation closes pending state, removes staging, clears the pending
  Cookie, and issues no ordinary RP session. A completed receipt and its revision remain unchanged.
  The Access test uses a separate PostgreSQL connection blocked on the real subject lock.
- The pending mutation cohort covers review, selection, completion POST and DELETE, and bootstrap
  with an invalid region. CSRF rejection precedes admission. A valid browser request receives the
  applicable 401, 403, or 409 without a region redirect. A 403 clears the pending Cookie.
- The specification distinguishes region adoption during review from a Phase 1 region change. The
  App and Org settings tests also verify the independent Region row and the standalone Identity hub
  section for Account Experience.

The initial Access run stopped in fixture and authorization setup because fixed reference IDs were
absent from the local test databases. A test-only Rails runner, with database identities checked
before insertion, replayed the existing fixed reference catalogs using idempotent inserts. The rerun
passed. An intermediate Governance run exposed Experience assertions which selected an arbitrary row
for a shared host. The assertions now select the test's own browser reference digest as well as the
host. No production Experience write behavior changed to address that test issue.

Final commands and scope (seed `29567`, one worker in each repository):

- Governance `RAILS_ENV=test PARALLEL_WORKERS=1 bin/rails test --seed 29567` with disposable
  per-realm snapshot signing keys and these paths:
  `test/integration/base_pending_sign_in_completion_test.rb`,
  `test/integration/base_pending_sign_in_admission_test.rb`,
  `test/integration/base_sign_in_arrival_test.rb`,
  `test/operations/base_sign_in_completion_writer_test.rb`,
  `test/operations/base_sign_in_experience_committer_test.rb`,
  `test/operations/client_registration_start_committer_test.rb`,
  `test/operations/base_fapi_login_exchange_operation_test.rb`,
  `test/operations/base_fapi_login_finalizer_test.rb`, and
  `test/integration/base_experience_cutover_test.rb`.
- Access `RAILS_ENV=test PARALLEL_WORKERS=1 bin/rails test --seed 29567` with
  `test/concurrency/base_sign_in_reservation_race_test.rb`,
  `test/services/visa/app/oidc_authorization_result_finalizer_test.rb`,
  `test/controllers/visa/app/oidc/results_controller_test.rb`, and
  `test/controllers/visa/app/sign/in/resolutions_controller_test.rb`.
- `bin/rubocop` passed on the changed Ruby files (20 Governance, 3 Access). `git diff --check`
  passed in both worktrees. Full suites and signed-in browser rendering were not rerun in this
  follow-up.

Governance passed 56 tests and 713 assertions. Access passed 77 tests and 833 assertions. Neither
run reported failures, errors, or skips.

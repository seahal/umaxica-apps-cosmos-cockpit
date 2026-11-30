# Base App identity registration and session confirmation

Base HEAD: `f5584d1eff0d723117353e2ea97db59dc0e215e8`.

## Worktree scope

The confirmation change builds on the existing uncommitted Inertia session inventory migration: the
controller, session page and component test already contained unrelated or prerequisite work. This
change adds localized confirmation props, gates both native forms with the existing accessible
dialog, and extends the component and HTTP coverage. Neither revoke action nor the JSON action URL
contract changed. No standalone commit was made because it would require including prerequisite
uncommitted work.

## Registration boundary findings

- The accepted Secret ADR assigns mutation scope `settings_secret_credential`; the view scope is not
  a substitute. Base's RP root-feature guard also blocks issuance, presentation, and mutation
  verification independently of the per-controller guard. The current reservation, presentation,
  confirmation, name and revocation operations raise `AccessOpDataUnavailableError`, and the legacy
  issuance code needs root-session authority. The old cache concern explicitly used `no-store`, and
  the old Turnstile concern guarded create in its including controllers. Base has a default
  `no-store` policy today. No unavailable guard or rate limit was removed. Capacity, invalid name,
  rate limit and missing Step-Up mutation claims remain unverified.
- The 2026-11-13 supersession in
  `specs/op-mediated-step-up/contracts/contact-registration-rp-migration-proposal.md` explicitly
  assigns contact proof to Access and rules out a local OTP route. No telephone registration,
  editing or unlink mutation was restored in this slice.
- The access log contained one telephone list GET returning 401, after a 302 for the same
  controller, with another private endpoint also returning 401 nearby. The matching application
  event at 2026-11-29 22:56:10 JST recorded `access_credential_missing`. It was rejected by the
  private RP authentication guard before the telephone Step-Up check. No adjacent verification
  callback establishes that this was a Step-Up return. The reason the browser omitted the credential
  is not established.
- Google and Apple follow-up is tracked in
  `docs/backlog/2026-12-01-base-app-social-link-access-rollout.md`. No provider or flag changes.

## Checks

- `bun run test gait/pages/base/app/identity/session_inventory.test.tsx`: 4 passed. Both target
  forms were tested for no submission when opened or cancelled and one native POST submission with
  the Rails DELETE override and CSRF field when confirmed.
- Targeted `oxlint` on the session page and component test passed. `bun run check` passed formatting
  then failed lint in unrelated passkey, experience and withdrawal files.
- `bin/rubocop`: 50 offenses across the worktree. Targeted RuboCop on the sessions controller and
  Step-Up integration test passed without offenses.
- `bundle exec erb_lint --lint-all`: passed, 3,499 files.
- `bin/rails test` for relevant credential, session, verification and Inertia tests could not boot
  without the local environment. Retrying with the tracked environment reached the test database
  connection. The focused Step-Up suite, including the new inventory-props test, still could not
  connect to the configured PostgreSQL socket outside the sandbox. `pg_isready` reported no
  response. No Rails assertions were executed.
- `git diff --check` and parsing both locale files passed.

### Rails rerun after the local services became healthy

`podman compose ps` showed the existing Cockpit PostgreSQL and Valkey services healthy. With the
tracked environment loaded and access to the local test socket, the following passed:

- `RAILS_ENV=test bin/rails test test/integration/step_up_required_response_shape_test.rb --include '/session inventory supplies confirmation|ending one or all other sessions/'`:
  4 tests, 137 assertions, no failures, errors or skips. This covers localized confirmation props,
  the action URL separation, and the existing single-session and all-other-sessions Step-Up
  enforcement.
- `RAILS_ENV=test bin/rails test test/controllers/base/app/identity/credential_lists_test.rb test/controllers/base/app/sign_outs_controller_test.rb test/controllers/base/app/verifications_controller_test.rb test/integration/base_app_step_up_classification_test.rb test/integration/base_app_secret_index_test.rb test/integration/inertia_page_contract_test.rb`:
  35 tests, 1,184 assertions, no failures, errors or skips. Secret assertions here establish the
  existing list and Step-Up behavior, not Secret mutation support.

The sibling Access checkout at `74fb23889` still routes the registration Secret resource to
`unavailable_ceremonies`. Its App Secret implementation record explicitly identifies the old
Base/COM management routes as historical. The service recovery did not supply an Access owner
contract for signed-in Secret mutations.

### Follow-up: a management API is not inherently required

The Access Secret sign-in controller already delegates Secret checking to Cockpit's
`secret_authentication` proof operation. That operation locks the Client and selects the same
`ClientSecretCredential.available_at` rows that Cockpit manages. An authorized local revocation
therefore does not need a second API just to notify Access. The signed-in management path and the
existing sign-in proof operation serve different purposes.

- Rename writes the credential and its source outbox together. The historical operation's external
  dependency was root/device authority and its Step-Up check, not the name update.
- Revoke additionally needs the capability guard and the existing audited lifecycle transition. Its
  effect on future Secret verification comes from the shared Cockpit credential record. Retirement
  and eventual purge are separate, and the current credential/outbox purgers still refuse without
  their retention dependencies.
- Cockpit already has a writer-side verifier for installed RP Step-Up evidence and a binding/session
  lock pattern in social unlink. That verifier checks session-wide evidence, not a Secret-specific
  resource binding or one-time use. The accepted Secret contract requires applicable operation
  binding and consumption, and the current Secret verification entry explicitly returns 503 for RP
  sessions. Reusing the RP verifier without deciding those requirements would substitute an
  authorization contract.
- Manual issuance additionally needs pending reservation, one-time presentation and storage
  confirmation bound to the RP session. The current controllers explicitly bind to the old root
  token, and the current writers refuse. The local expiry writer alone does not establish that the
  complete lifecycle can run without Access-owned state.

The remaining decision is whether to authorize an RP-local Secret management contract using the
existing Access Step-Up handoff, and which operation bindings or single-use evidence it must retain.
No new endpoint or production authorization change was made in this follow-up.

The current RP callback already gives a potential local binding point. Installed evidence has a
non-null foreign key to its verified RP Step-Up state, and that state stores a normalized return
target. It does not persist an operation or resource authorization. In particular,
`VerificationBase#require_local_rp_step_up!` returns on any current RP evidence before the legacy
Secret-specific requirement is built. The return target by itself is navigation data, not a mutation
grant, and cannot distinguish rename from revoke. A local contract would have to bind the intended
action and target to the admitted state, then verify it at the writer with the actor, RP binding and
session locked. If a grant is single-use, its consumption and the source mutation need a documented
order and retry outcome. Merely lifting either 503 guard or adding the historical scope to the
controller does not implement these guarantees.

### Independent session commits

The user approved separating the existing Inertia session migration. Commit `240490594` contains
that migration, and `966f5044a` contains the confirmation change. Commit hooks passed with the
tracked local environment loaded. The earlier worktree scope note predates this split. The user also
approved the no-new-API Secret approach. See the local management proposal for the persisted shape
awaiting review.

### Approved local Secret implementation in progress

HEAD: `966f5044a` (session confirmation). The user approved the additive RP intent and Zenith
receipt shapes. The uncommitted implementation adds both migrations and models, an immutable intent
type, transactional intent persistence on Step-Up start, and the authorization/receipt boundary used
by the reservation, name and revocation writers. The new writer verifies the installed evidence, its
originating state, browser nonce, RP session and binding, and the exact operation and target. It
keeps the RP locks through the Zenith transaction so the operation receipt and credential changes
commit together. No Access API changed.

The guard remains in place. This slice does not yet admit management intents from HTTP or implement
presentation and storage confirmation. The migrations and positive HTTP registration paths have not
been verified. The initial test attempt encountered an existing test-process lock. A retry for the
intent and missing-authority tests passed 23 tests / 75 assertions before adding the reservation
writer. The broader rerun after adding reservation reached 24 tests / 78 assertions with one
failure. The old JWT-based rename HTTP test expected 503 but received 401 before the mutation; its
existing no-outbox assertion passed. The test still needs conversion to an actual RP Step-Up browser
path. Changed-file RuboCop and `git diff --check` passed.

### Manual management browser flow

Tested from HEAD `966f5044a` with the in-progress Secret changes, both additive migrations, and the
pre-existing dirty checkout. Applied migration versions `20261201170000` and `20261201170001` to the
local, test-only RP and Zenith databases with the scoped Rails `db:migrate:up` tasks. Cross-checked
the generated table, FK and unique-index definitions against the test catalog. The checked-in SQL
additions are logged tables. The test DB uses its existing unlogged test policy. No development or
deployed database was migrated.

- The two focused Rails journeys passed 93 assertions. This exercises existing Access PAR/token/JWKS
  exchanges through the real Cockpit verification and callback routes with Access HTTP responses
  stubbed. The browser receives a rotation cookie and the next request uses the installed intent.
  Tests exercise operation substitution, stale tab locators, the display response and no-store,
  duplicate presentation, storage declaration, rename and invalid names, revoke, full capacity, and
  the fifth/sixth request boundary.
- The protected presentation POST generates and displays one value in the same transaction as its
  source records and receipt. There is no reusable encrypted payload or fallback value in the manual
  path. The plaintext is not an Inertia prop. Passkey-derived issuance and the old payload reattempt
  route remain unavailable.
- Chromium Playwright presentation fixture passed three tests for pagehide, restored page
  suppression, and native form validation and submission. This is not a live Access browser
  deployment test. Five targeted Vitest tests and all 3,499 ERB templates passed.
- Full `bun run check` remains red in PasskeyShow and unrelated Experience and withdrawal type/lint
  checks. Whole-repo RuboCop also reported offenses in the dirty checkout.
- The broader Rails regression run finished with 232 tests / 4,706 assertions, three failures and no
  errors. The failures were two Org operator mutations returning 503 and a Base App
  birthdate-cancellation redirect expectation missing the existing scope query parameter. The Secret
  and session confirmation cases passed in that run.

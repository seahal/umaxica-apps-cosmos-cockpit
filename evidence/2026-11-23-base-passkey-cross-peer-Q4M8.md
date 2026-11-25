# Base App passkey registration across the signed peer boundary

Governance HEAD `ee7adee90d120666a83dc8d20065fa5b27773aa0` and Access HEAD `72009faeee9c67eb0c73d704cbfe77223377d6f9`.
Both worktrees included uncommitted implementation and schema changes.

Ran `direnv exec . env RAILS_ENV=test bin/rails runner` in both repositories concurrently with
temporary scripts. Governance created a disposable Client, RP session and issued enrollment row.
Access used its Rails HTTP enrollment page, CSRF protection, challenge store and a virtual
WebAuthn authenticator. Access signed production-format admission and candidate requests.
Governance verified the request signatures and the signed credential record, advanced the
enrollment, and signed both responses. Access verified both responses and returned to the
fixed Governance completion path. Governance committed the candidate through the finalizer and
observed one passkey. Both processes exited 0 and cleaned up their disposable data.

A private temporary directory substituted for the peer HTTPS transport and pinned reciprocal
public keys substituted for JWKS discovery.

A second run used the same virtual authenticator for an assertion after enrollment. Access
verified the assertion and the credential commit response. Governance independently queried the
writer without the query cache and confirmed that the enrolled credential's last-use timestamp
was updated. Both runners exited 0. The Governance completion controller, OIDC session issuance
and real browser navigation remain outside this verification.

After moving Access admission to POST, the two runners passed again. The Access request
sequence asserted that GET rendered the confirmation form without contacting Governance, a
POST without its authenticity token was refused before contacting Governance, and a POST
with the form token admitted the attempt. Registration and the resulting assertion still
completed with both processes exiting 0.

Ran `direnv exec . env PARALLEL_WORKERS=1 bin/rails test
test/operations/rp_passkey_enrollment_finalizer_test.rb
test/resolvers/step_up_evidence_resolver_test.rb` against disposable test data.
All 13 tests and 71 assertions passed. The capacity test confirmed that two distinct
PostgreSQL connections requesting the tenth slot for one Client produced one issued
reservation and one capacity refusal, with exactly one unfinished attempt persisted.

Ran `direnv exec . env PARALLEL_WORKERS=1 bin/rails test
test/operations/rp_passkey_enrollment_finalizer_test.rb` after adding the removal race.
All 3 tests and 28 assertions passed. Starting with two ADVANCED passkeys, three
distinct connections raced one finalization and two removals. Finalization completed,
at least one removal was refused, and the number of removal audits matched the
number of deleted passkeys.

Ran `direnv exec . env PARALLEL_WORKERS=1 bin/rails test
test/controllers/base/app/identity/passkeys_controller_test.rb`. All 7 tests and 38
assertions passed. The completion POST with a valid result reference and the matching
authenticated RP session returned 403 without the initiating browser binding. The
candidate, passkey count and audit count remained unchanged.

Started the bundled Playwright Chromium on an empty page and registered a resident-key,
user-verifying CTAP2 virtual authenticator through DevTools. The command required host
execution because the managed sandbox blocked Chromium process initialization. This
confirmed browser tooling availability. The application flow was outside this smoke check.

A subsequent Chromium run used the rendered Access page and a DevTools CTAP2 authenticator.
With `Referrer-Policy: no-referrer`, Chromium sent a null Origin on native form navigation
and Rails returned 422. A browser-only comparison verified that same-origin CORS fetch
preserved the Origin without sending Referer. Enrollment forms now send their CSRF token
with fetch and navigate on the server-provided destination. Access kept its no-referrer policy.

In the successful run, Playwright forwarded intercepted requests to the Access Rails request
stack, with peer signing and disposable data handled as above. Chromium created and submitted a
passkey through the rendered page, Access returned the completion destination, and Governance
verified both signatures and committed the candidate through its finalizer. Both runners exited
0. This run intercepted the destination and called the finalizer directly, so it did not
exercise the Governance completion form, Jump, or full OIDC sign-in in the browser.

A later run exercised Governance's actual completion action from Chromium. The Governance
runner seeded a disposable App RP session and step-up evidence, then sent the start GET and
CSRF-protected POST through Rails. It extracted the Access destination from the issued Jump
ticket for the local harness. Chromium used that destination, created a credential on the
Access page, visited the actual Base App completion page, and submitted its form. Both
completion requests returned 200 and the Governance writer contained the new passkey.
The test exposed a missing `ri` in the Access form actions. With the regional parameter
preserved, the browser reached the inventory destination and both runners exited 0.

The Jump gateway and the final inventory navigation were intercepted. The test used locally
seeded authentication evidence and the Rack test session's cookie jar, so it did not verify
step-up or authentication through the full OIDC flow in a deployed browser environment.

The next two-process run kept the same Chromium DevTools virtual authenticator after
successful completion and called `navigator.credentials.get` from a local page on the
configured Auth origin. Access verified that real browser assertion using its production
authenticator and a signed lookup and commit with Governance. Governance read the
credential from the writer and confirmed that its last-use timestamp was updated. Both
runners exited 0. The local page supplied the challenge to the browser and the runner called
the authenticator directly, leaving the interactive sign-in and OIDC token issuance paths
outside this browser run.

The Access command `direnv exec . env PARALLEL_WORKERS=1 bin/rails test
test/controllers/visa/oauth_pushed_authorization_requests_controller_test.rb:313`
stopped in `db:test:prepare`. A test-only runner against the existing App test setup
invoked that one case without schema preparation. It stopped before the first assertion
with a missing Japanese attribute translation for `client_token.user_token_status`.

Re-ran the same case through `bin/rails runner` against the existing App test schema.
The temporary runner supplied the missing token, step-up audit and authority-stop reference
rows inside the test's transaction. The single case passed all 90 assertions, including
passkey step-up, authorization-code exchange and refusal after authority stop. This was
the existing Access integration test with its normal proof-service test doubles.

Separately, Governance's `JumpRtIssuer` generated a settings enrollment ticket in the
test environment. Edge Jump at `39deaf1672ed7f5a58caa2b21d2fbf00a56cb9f9` verified it using the corresponding
public JWK and a test-origin registry. Jump issued a redirect preserving the exact Auth
path, enrollment reference and `ri=jp`. The production registry also contains the Base App
to Auth App edge. This check exercised Jump's entrypoint in-process with no external
requests or deployed gateway traffic.

Ran the App and Org passkey controller suites, the step-up evidence resolver suite and
the enrollment finalizer suite together with `PARALLEL_WORKERS=1 bin/rails test`.
All 24 tests and 148 assertions passed. The App rename test covered names of 31, 32
and 33 characters, whitespace-only input, and repeat submission. It exposed an RP
subject mismatch for the prefixed OIDC form. The step-up and enrollment boundaries
now compare the verified session subject with the owner using the two forms supported
by the App identity resolver. The test also confirmed one audit event per saved change.

Re-ran the Chromium enrollment, completion and assertion harness with
`OidcSubject.for(actor)` as the seeded RP session subject. Both runners exited 0,
Governance persisted one passkey through the browser completion POST, and the writer
recorded use of the same credential after verifying the browser assertion.

Ran `PARALLEL_WORKERS=1 bin/rails test test/operations/rp_passkey_enrollment_finalizer_test.rb
test/controllers/base/app/identity/passkeys_controller_test.rb`. All 13 tests and 98
assertions passed. Completion after another writer filled the account's last slot
returned a refusal, stored a terminal attempt transition, and added neither a credential
nor a registration audit event.

Re-ran the same controller and finalizer tests after handling duplicate credentials.
All 14 tests and 106 assertions passed. A distinct attempt using the same credential
was refused without adding a passkey or audit event. Replaying the original attempt
still returned its completed outcome.

Ran `PARALLEL_WORKERS=1 bin/rails test test/operations/rp_passkey_enrollment_finalizer_test.rb`.
All 6 tests and 51 assertions passed. The recovery test constructed the committed
principal and expired RP candidate directly with the production writers, representing
the state after the RP completion transaction failed. Only the original browser binding
could recover the completion. Recovery did not insert a second credential or receipt.

The same finalizer/removal suite then passed all 7 tests and 61 assertions with a
NORMAL account at its last passkey. The account had an active Google binding and TOTP.
Deletion was refused before the local RP session carried recent Google authentication
evidence. With that evidence installed as a test fixture, deletion committed, the signed
child was deleted, one audit record was retained, and the Google binding, TOTP and
existing step-up evidence still worked in the applicable checks. The test did not
contact Google or Apple.

Ran the App and Org passkey controller tests and the enrollment finalizer tests
together. All 18 tests and 136 assertions passed. An authenticated Client requesting
another Client's passkey received 404 on GET detail, GET edit, PATCH and DELETE.
The foreign passkey and its audit history remained unchanged.

Dumped `test_rp_base_app_db` and `test_op_base_app_db` to temporary paths using
`ActiveRecord::Tasks::DatabaseTasks.dump_schema`. Compared the passkey enrollment
tables and associated DDL with the current worktree structure files, normalizing
test-only unlogged objects and PostgreSQL attribute versions. All 31 Governance and
14 Access DDL sections matched, and the test dumps listed the three enrollment
migration versions. The repository-wide `RAILS_ENV=test bin/rails db:verify_no_schema_drift`
gate reported drift in both worktrees. That gate also reports unstaged schema changes,
so the targeted match does not establish a clean repository-wide result.

The finalizer suite passed 8 tests and 66 assertions after adding a binding-revocation
race. PostgreSQL reported that the completion connection was blocked on the RP binding.
The other connection revoked and committed the binding first. Completion then refused,
leaving the candidate, credential count and audit count unchanged.

The finalizer suite then passed 8 tests and 70 assertions, including a second live RP
session for the same Client. That session had the exact candidate result reference
and browser binding but could not complete the attempt or create an audit event.
The original RP session could still complete it.

Ran the existing Access case `the browser returns an authenticated Base App ceremony
to the registered callback for passkey` for ordinary sign-in, with the same scoped test
reference rows described above. All 69 assertions passed, including root issuance,
the registered callback, and the PKCE/DPoP token exchange.

Integrated that case with the local two-process Chromium registration harness. The candidate
was committed through the real Governance browser completion POST. Access requested an
assertion against its own sign-in challenge, and the same Chromium authenticator generated
the assertion with the newly enrolled credential. The actual Access verification controller
used production signed lookup and commit requests to Governance. The existing Rails integration
requests followed the Auth handoff and Visa result, then exchanged the authorization code.
All 62 assertions in the adapted case passed and both processes exited 0. The difference
in count is the replacement of fake-credential helper assertions by the live browser and
peer assertions. OIDC navigation used the isolated Rails request harness and its test
forgery settings. A deployed HTTPS origin and the relying-party browser callback cookie
were outside this run.

Final Governance verification ran the App and Org passkey controllers, registration
operation, enrollment finalizer, step-up evidence resolver and verifier together.
All 50 tests and 313 assertions passed. A separate test runner with global fixture
loading disabled ran the signed settings API case and the removal guard suite against
the prepared test reference data. All 10 tests and 40 assertions passed. The broader
combined run had been interrupted by a shared fixture foreign-key error. The
registration operation's direct-delete test also required eager-loading the signed
child association under strict loading.

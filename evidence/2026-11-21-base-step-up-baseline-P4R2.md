# Base App and Base Org step-up baseline

HEAD: `6334a626f77e1a92e603d346334425748a105eeb`. The worktree already contained uncommitted changes.
The command ran against that worktree. The impact of those changes on test
behavior was not established because Rails did not finish booting.

`bin/rails test` was invoked with the selected step-up start, dispatch recovery, evidence, state, and audit tests.
Rails exited with code 1 during configuration because `PUBLIC_BASE_SERVICE_URL` was
missing. No assertions ran and no baseline test outcomes were established.

Implementation stopped at the Access PAR migration decision. Both existing
pushed-request tables lack the required NOT NULL purpose column. The accepted
Access specification calls for an owner decision if existing rows require a
default or backfill. No schema changes or data operations were run.

## Follow-up after the specification revisions

R-1a supersedes the original migration decision above. It specifies separate
step-up request tables and leaves the shared pushed-request tables unchanged.

`direnv exec .` loaded the approved environment. The test runner reached
PostgreSQL, but connecting to `tmp/pg/.s.PGSQL.5432` returned
`Operation not permitted`. No test assertions ran.

The resolver and challenge now use the canonical ACR, and the existing
integration test expectation was updated. RuboCop passed for the three changed
Ruby files. End-to-end acceptance remains unverified.

## Test database access follow-up

The authorized test invocation connected to local PostgreSQL.

Both evidence-table migrations applied to the test databases. The step-up evidence resolver test file passed (4 runs, 22 assertions), including the App freshness boundary and write-side evidence comparison. The cross-repository callback remains unverified.

## Follow-up verification

The App and Org callbacks passed signed ID Token installation and logout
during exchange tests with Visa HTTP responses simulated (4 runs, 26
assertions). Targeted start and resolver tests passed (11 runs, 97
assertions). Signed Governance TOTP verification (1 run, 8 assertions) and
email OTP delivery to the test mailer (1 run, 9 assertions) passed for App.

A browser run across both services remains pending. Individual verification
runs do not establish the remaining acceptance criteria or the behavior of
existing sign-up, sign-in and sign-out across the full suite.

## Acceptance coverage by realm

| Criterion | App | Org |
| --- | --- | --- |
| AC-1 | `app HTTP cancellation redirects to the stored page once without authorizing it` exercises the real start endpoint, step-up PAR fields and Jump redirect. | The corresponding Org HTTP test exercises its own host and cell. |
| AC-2 | `app HTTP callback installs evidence and redirects only once` checks 303, one installed row and 409 on replay. | The corresponding Org HTTP test checks the same contract. |
| AC-3 | `app birthdate and passkey detail reuse the same step-up evidence`; both protected reads check all five age boundaries. | `org birthdate and passkey detail reuse the same step-up evidence`; same HTTP coverage. |
| AC-4 | `a local RP login alone cannot authorize destructive withdrawal`. | `an RP-local Org session without an OP step-up event is challenged before withdrawal`. |
| AC-5 | `app HTTP callback installs evidence and redirects only once` rejects another session belonging to the same actor. `app installed step-up evidence cannot authorize an actor in the other realm` and the three installed-evidence revocation tests verify refusal on cross-realm use, sign-out, Back-Channel Logout and direct session revocation. | The corresponding Org tests cover the same boundaries in the Org cell. |
| AC-6 | The App callback tests cover pending expiry, unknown and replayed state, browser mismatch, malformed or wrong-issuer callbacks, OP error, PKCE/DPoP refusal, and invalid signed claims. The tests check absence of evidence and the audit outcome, including one expiry fact at 15 minutes. | The corresponding Org tests cover the same callback and audit cases. Visa redemption rejection is simulated using the error shapes verified in Access. |
| AC-7 | `Base APP step-up records refusal on a Visa outage and rejects an unbound callback`; `app callback records an indeterminate code exchange on Visa timeout`. | Corresponding Base ORG start and Org callback timeout tests. |
| AC-8 | The HTTP start test checks the canonical ACR in PAR, and the signed callback rejects another class. A source scan found the retired ACR only in the Governance spec's historical and acceptance text. | The corresponding Org tests check the same canonical ACR and refusal. The source scan covered both repositories. |
| AC-9 | `app avatar transfer reserves only if the installed proof survives the transactional recheck` creates a pending reservation with real installed proof and rolls back if it expires at the transactional check. The separate entry test rejects absent, expired and foreign proof. | The corresponding Org tests exercise the same reservation and rollback behavior with a bureau-owned Avatar. |
| AC-10 | `app Secret sign-in can step up with passkey` and the corresponding TOTP test verify HTTP 401 before step-up and evidence installation after an eligible callback. Visa HTTP is simulated. | `org Standby authentication cannot start Base FAPI step-up` verifies the sign-in evidence model rejects Standby and the start issuer independently refuses it without HTTP or persistence. |
| AC-11 | Callback suite scopes outbound stubs to Visa origins. The protected birthdate and passkey reads pass with an empty HTTP adapter. | The same transport checks run for Org. |
| AC-12 | `app HTTP callback installs evidence and redirects only once` compares the session, sign-in evidence and existing refresh record before and after success. | The corresponding Org test performs the same comparison. |
| AC-13 | `app HTTP cancellation redirects to the stored page once without authorizing it` checks 303, no evidence, unknown and terminal state refusal, and a continuing 401 challenge for the protected page. | The corresponding Org HTTP test verifies the same contract. |
| AC-14 | `app callback refuses TOTP in Advanced Security Mode`. | `org callback refuses TOTP in Advanced Security Mode`. |
| AC-15 | The signed callback tests reject each missing FAPI claim, a foreign sid or subject, and a different App authentication epoch. Visa HTTP is simulated. | The corresponding Org tests reject each missing Org FAPI claim and a foreign sid or subject. Visa HTTP is simulated. |
| AC-16 | The App callback tests refuse installation after sign-out or the Back-Channel Logout revoker commits during exchange. The HTTP success test then verifies a successful Visa refresh using the original RP credential at the status deadline. | The corresponding Org tests cover the same behavior. Visa HTTP is stubbed at the transport boundary for both realms. |

The owning development databases were dumped to temporary files. The App
and Org RP structure files gained only the step-up evidence schema sections
and migration versions. The App Zenith proof receipt dump also differs in
existing operations unrelated to step-up. Its structure file requires
separate reconciliation before incorporating the new OTP constraint.

The App and Org callback tests confirm pending expiry at 15 minutes. A
callback received at the boundary records expiry, with no token request,
return target or evidence (18 runs, 98 assertions for the callback suite).

## Full CI follow-up

`direnv exec . bin/ci` reached the full Rails suite after repository
knowledge checks, smoke boot and JavaScript tests passed. RuboCop also
reported findings elsewhere in the dirty worktree. The step-up request
verifier and Org proof committer checks were addressed and the changed
files passed targeted RuboCop. Gem audit reported Puma advisories and the
Brakeman version gate also failed.

The full Rails suite finished with 7,823 runs, 40 failures and 25 errors.
The separate authentication invariant checks passed (18 runs, 47
assertions). Earlier results for the full suite are unavailable. Two
step-up outage tests still used the prefixed subject of the older RP
fixture. They now use the Base FAPI raw subject and simulate a connection
failure at the outbound HTTP boundary. The tests confirm that the pending
state becomes refused, the requested and refused audit rows are durable,
and no success event or credential identifier is logged. The combined
outage, callback and App proof suite passed (36 runs, 275 assertions).


## Original AC-10 conflict for Secret-established App sessions

The Base FAPI step-up spec AC-10 requires refusal before initiation for a
Secret-established session. The accepted Base Secret contract and Secret
phase 1 ADRs allow a normal Secret-derived session to perform a later
step-up with another eligible method. The existing authentication-context
guard rejects Org standby and does not classify a normal App session as
ineligible because it used Secret. Implementation of the conflicting App
criterion is paused pending explicit precedence. No sign-in or step-up
behavior was changed in this check.

## Owner decision on App Secret sessions (2026-11-21)

The owner agreed that App sessions established with Secret may step up
using a separate, previously registered method at the strength required
by the operation. Secret sign-in alone grants no step-up evidence. A
user-verified passkey offers phishing resistance; TOTP adds independent
credential verification but can be phished; email OTP protects against
Secret-only compromise if the verified mailbox remains under the owner's
control. Email OTP is weaker than the other methods, particularly for
account-control changes. This decision preserves the existing Security
Mode and operation policies and grants no new authorization to enroll or
replace factors. AC-10 now follows the accepted Base Secret ADR. Org
Emergency (Standby) remains ineligible for step-up.

The Governance callback suite passed after the decision (60 runs, 346 assertions).

## Development browser recheck

Visa discovery now serves the required endpoints in both realms. A new
App test session reached the protected passkey page and received 401.
The first step-up POST exposed missing step-up status and delivery
reference rows in the development RP cells. The existing migration IDs
were restored in those cells using insert-if-missing operations. On retry
the browser received 303 from the start endpoint and reached Auth's
step-up page via Visa PAR and handoff. Credential verification and
callback were not observed in that run.

A subsequent App Chromium run with a virtual user-verified passkey
completed the live Access and Governance flow. The protected passkey
detail returned 401 before verification. Auth accepted the assertion,
Visa posted the authorization result, and Governance returned 303 from
the callback. The same protected read returned 200 in the same browser.
An earlier attempt persisted evidence but returned 500 because the
development duplicate-query detector raised while validating state
associations. The callback now reuses one status lookup across its
dispatch and installation transactions.

Org browser verification remains blocked before step-up. Access rejected
the existing Org sign-in options POST with HTTP 400 and logged a CSRF
authenticity failure. The Org step-up callback and enforcement tests
exercise the Org cell independently.

The combined callback, recovery, start and enforcement regression passed
after the browser fix (71 runs, 450 assertions). The Visa outage tests
now fail the first outbound request whether discovery is already cached
or must be fetched. RuboCop passed for the four files in this follow-up.

The expanded callback suite passed (79 runs, 462 assertions). RuboCop
passed for the callback test file.

The App and Org malformed-result tests confirmed 409 without redemption
for wrong issuer, missing code, and ambiguous code plus error. A correlated
OP error records one refusal. The callback suite passed (81 runs, 498
assertions), and RuboCop passed. AC-6 requires one audit fact for each
rejection outcome. The current early returns for malformed or unbound
callbacks bypass the outbox. Unknown state also lacks a trusted existing
state reference for the current audit schema. The audit mapping for these
branches remains unresolved.

Access's live-grant HTTP tests passed again for both realms (2 runs,
163 assertions). For step-up redemption, Access returns HTTP 400
`invalid_request` for a different DPoP key and HTTP 400 `invalid_grant`
for a mismatched PKCE verifier. Governance's `BaseFapiVisaClient#redeem`
raises the same `ExchangeFailed` for those explicit responses and for a
transport timeout. The RP callback currently records the
`exchange_timeout` audit reason and an indeterminate dispatch for both.
This leaves AC-6's refusal classification unresolved at the RP boundary.
The discrepancy was recorded without changing the shared redemption
contract used by ordinary sign-in.

The RP now treats Access's explicit HTTP 400 redemption refusals as a
terminal step-up refusal with audit reason `op_error`. Transport
timeouts still record an indeterminate outcome. The refusal handling
applies only to step-up redemption. App and Org callback tests use
the Access error response shapes at the outbound HTTP boundary. The
callback and shared FAPI client suites passed (91 runs, 689 assertions),
and RuboCop passed for all three changed files.

For both realms, two independent HTTP browser contexts sharing an RP
session started separate requests with different browser-binding digests.
The second browser could not redeem the first request, and the first
browser could still cancel it. The targeted tests passed (2 runs, 26
assertions); RuboCop passed. The early-rejection audit gap remains.

A mismatched browser binding on an otherwise correlated pending request
now writes one durable `step_up.attempt_rejected` fact with reason
`foreign_browser`. The existing source transaction locks the pending
request; repeat callbacks return 409 without writing another fact.
Both browser contexts and the original cancellation are exercised in
each realm. The callback suite passed (87 runs, 564 assertions).
Unknown state and other early-rejection audit paths remain outstanding.

Wrong issuer, missing code and conflicting code plus error now produce a
deduplicated `state_mismatch` fact after the RP has correlated the
pending request to the authenticated session and initiating browser.
These responses still return 409 and leave the pending request intact.
The callback suite passed (87 runs, 566 assertions), as did RuboCop.

A correlated replay after installation now writes a deduplicated
`duplicate_callback` rejection fact under the existing state lock.
The callback and dispatch recovery suites passed (88 runs, 574
assertions), and RuboCop passed for all three changed files.

A later manual App run also completed against the live development
services. The sanitized request logs show birthdate 401, PAR 201,
Auth passkey verification 303, Visa code exchange 200, Governance
evidence creation and callback 303, and birthdate 200. This run
verifies the App birthdate read with an actual OP response.

App and Org now audit an unknown state for an active, authenticated RP
session. The audit uses a domain-separated digest of the trusted session
identifier, with one fact per session for this category. It stores neither
the credential nor the incoming state. The unknown callback returns 409;
the original pending request can still be cancelled. The callback suite
passed (87 runs, 572 assertions), and RuboCop passed.

The checked-in App Zenith dump still omits the OTP proof constraint
and the earlier migration versions that define the existing sign-in
and registration proof operations. A full replacement with the local
dump would include unrelated changes; marking only the OTP versions
applied could let older migrations subsequently replace the constraint.
The existing uncommitted dump edits were left in place.

The focused App OTP regression passed in both repositories. Access
`step_up_codes_test.rb` passed 2 tests and 24 assertions. Governance
`client_authentication_proofs_controller_test.rb` passed 16 tests and
162 assertions, including verified contact delivery, resend limits,
ownership and one-time use of TOTP, and the signed account status
contract in both realms. These are separate HTTP boundary tests.


## Final signed-PAR development browser run

Both App and Org completed ordinary passkey sign-in, then protected
passkey detail 401, signed PAR with the RP subject and grant expectation,
Auth passkey verification, Visa code redemption, Governance callback 303
and protected passkey detail 200. The browser used virtual user-verified
passkeys. The RP reuses the already resolved actor within the request to
avoid duplicate DB queries during protected reads in development.

The final combined FAPI client, start, callback and enforcement
regression passed (100 tests, 799 assertions). RuboCop passed for all
four Governance files in this follow-up.

The repository's temporary-dump verifier (`bin/rails
db:verify_no_schema_drift`) returned nonzero and listed 16 files,
including App Zenith and the two RP cells. Each earlier App Zenith
receipt migration missing from the checked-in version set changes or
validates that same constraint, and the first also widens the operation
column. A complete replacement from the local database would mix this
work with broader dump differences and existing uncommitted edits.
The verifier did not change the worktree, and the checked-in dump was
not hand-edited.

The final full Governance CI run had 7,896 Rails tests, 34 failures
and 24 errors, alongside JavaScript, style, Gem audit and Brakeman
failures. Authentication invariants passed (18 tests, 47 assertions).
The Org birthdate challenge test now uses the current RP session
cookie contract, and the OTP proof receipt validates the 32-character
database limit. Both named tests passed on retry (2 tests, 16
assertions). Other string-length contract tests still fail separately.
The remaining CI failures were not all classified against a pre-change
baseline.

The final CI route ownership failures identified the signed account
proof API used by both step-up realms. Its pre-existing route had no
named runtime owner. Governance now assigns that exact App endpoint
to `rp-base-app-ww`; the proof contract and request authentication
are unchanged. The route ownership and proof controller suites
passed together (31 tests, 213 assertions), and RuboCop passed.

After owner approval, `bin/rails db:schema:dump:app_zenith` regenerated
the App Zenith dump into a temporary file. The existing dirty dump was
preserved in a separate snapshot. Comparing the two showed no removals
beyond the superseded receipt constraint and its column metadata. The
generated file adds the updated OTP receipt constraint, existing email
H3 objects, and 18 version records backed by migrations in the two
configured App Zenith migration directories. All existing version
records remain. The published file matches the Rails output byte for
byte.

After the App Zenith dump reconciliation, full Governance CI finished
with 7,896 Rails tests, 31 failures and 23 errors. Of the 54 failing
test names, 53 appeared in both earlier CI logs. The sole new failing
test was an order-dependent step-up outage stub: when discovery was
cached the client made a direct PAR POST, which the stub did not cover.
The stub now handles both HTTP paths and asserts a single attempt.
The focused rerun passed (20 tests, 223 assertions) and RuboCop passed
for the updated test. The full run was before this test-only correction.
Authentication invariants passed (18 tests, 47 assertions). JavaScript
style, the Inertia mock, Ruby style, Gem audit and the Brakeman version
gate continue to fail. Ruby style includes formatting in the step-up
email proof test. There is no complete pre-step-up run for causal
classification of all remaining failures.

The final style follow-up changed only the step-up email proof test.
Full Governance CI reran afterward. RuboCop dropped from 51 to 48
offenses. The three removed findings were the step-up test findings;
all 48 remaining findings matched the previous run by file, rule and
source text. Rails ran 7,896 tests with 32 failures and 21 errors.
All 53 failing test names appeared in previous CI runs, and the
step-up observability test no longer failed. Authentication
invariants passed (18 tests, 47 assertions). JavaScript style and
tests, Gem audit, the Brakeman version gate and repository-wide Ruby
style still failed. Repeatability predates this follow-up; a complete
baseline before the broader step-up implementation is unavailable.

The combined final focused regression passed. Access ran 52 tests
and 1,163 assertions covering PAR, the ordinary Visa authorization
boundary, step-up OTP, and account-proof dependency refusal.
Governance ran 122 tests and 846 assertions covering the RP start
and callback, outage observability, proof controller, and route
ownership. Both runs reported zero failures and errors.

For both realms, the signed-token tests now assert one durable
`step_up.refused` audit fact with `op_error` for every missing required
claim, wrong ACR, wrong subject and wrong sid, in addition to checking
that no proof was installed. The callback suite passed (87 tests, 642
assertions); RuboCop passed.

Each realm's pending-expiry test now asserts one durable
`step_up.expired` audit fact at the 15-minute boundary. The callback
suite passed (87 tests, 644 assertions), and RuboCop passed.

Chromium repeated normal sign-in and step-up after the Access
browser-gate update, against Governance HEAD
`c7d2d7e48d83326e50deca581ed14adafa4c8e85` with local changes. In
both realms the protected page returned 401, the callback returned
303, and the same protected page then returned 200.

## Org in-request IAM and Support browser verification

Chromium used virtual passkeys and synthetic development principals. The
Org grant form challenged with 401 before step-up. The Auth and Visa
ceremony returned to the RP with 303 and the form then rendered 200.
Grant issuance, grant revocation and Support session revocation were each
submitted from their rendered confirmation forms and returned 303.
Database checks confirmed the grant's issuing and revoking operator,
the target App RP session's revocation with its OP binding still active,
and three successful Chronicle records. Avatar transfer remains pending.

The first browser run exposed repeated capability lookups on the grant
form. The form now loads the applicable grants in one query. The first
full CI run reported 55 Rails failures or errors, 53 of which appeared
in earlier runs. The two new failures were a stale expectation that
Support returns 503 instead of challenging for proof, and an additional
challenge on the read-only IAM revocation confirmation. The test now
asserts the Support challenge, and the IAM confirmation retains its
previous capability-only check. The actual revocation POST still
requires step-up. The four relevant browser-boundary integration tests
passed with 46 assertions after those corrections.

The browser sequence passed again after both CI corrections. The final
Governance CI run reported 7,898 Rails tests, 32 failures, and 22 errors.
All 54 failing test names appeared in earlier CI logs. The authentication
invariant guard passed all 18 tests and 47 assertions. The JavaScript
style, Ruby style, gem audit, Brakeman, and JavaScript test gates repeated
the earlier CI failures. RuboCop reported the same 48 existing offenses
and passed on the three files changed for the CI and browser corrections.

## Org IAM revocation replay and isolated browser verification

The worktree HEAD at evidence update was
`73a973d4a093374b8bd973c8159cc4f9b76add54`. The verification exercised the
local implementation in a worktree with uncommitted changes.

The revocation POST checks the operator's current IAM permissions and
Org RP step-up evidence on every submission, including replay. An
identical request for a confirmed revocation returns the same 303 and
Location using the existing IAM outcome. A different authorized operator
or a change to the target or reason returns 409 for the same operation ID.
A definitive last-holder rejection is stored in Chronicle with
`result=failed` and `rejection=last_holder`. Matching retries return the
original 422 and reason. This used the existing data model.

Chromium exercised a successful revocation after a virtual-passkey
step-up. The original POST and matching retries returned 303 to the
same grant. A separate run sent two matching requests together on the
first submission and both returned 303. Database checks in both runs
confirmed the revocation and one successful audit and one IAM outcome
per tested operation.

For the last-holder check, a separate Governance process used isolated
Org Zenith, Org RP and Chronicle databases. The isolated Org Zenith
database excluded existing capability grants. A synthetic operator had
the sole in-force grant of the protected capability. The browser used
the development Auth and Visa services with dedicated test credentials.
The existing grants in the shared environment were untouched.

In Chromium, the protected page returned 401 before step-up, the
callback returned 303, and the protected page then returned 200. The
initial revocation form POST and the second submission used the same
operation ID and reason code. Both returned 422 and displayed the same
last-holder message. The isolated databases confirmed that the grant
remained in force with one eligible holder, with exactly one failed
Chronicle record for the operation and zero IAM mutation receipts.
Earlier attempts exposed a browser routing issue and an Auth rate
limit. The completed run used a local TLS proxy for every Governance
redirect and passed with the normal rate limiting in place.

Request tests injected Chronicle connection errors. A read failure
returned 503 before mutation. A result-write failure after commit also
returned 503, and retry left the original intent and one mutation
receipt. The IAM controller tests passed with 9 tests and 81 assertions.
Targeted RuboCop passed. Avatar transfer and full CI were deferred for
this follow-up.

# Social link start handoff verification

- Governance HEAD: `ee7adee90d120666a83dc8d20065fa5b27773aa0`.
- Access HEAD: `72009faeee9c67eb0c73d704cbfe77223377d6f9`.
- Both worktrees had uncommitted changes. Verification included the relevant uncommitted social-link files.
- Governance: the handoff envelope, attempt, issuer and finalizer tests passed against the disposable PostgreSQL environment (4 runs, 37 assertions). Scoped RuboCop passed for nine Ruby files. Scoped ERB lint passed for the preparation template.
- Access: six existing provider middleware tests passed (71 assertions). Scoped RuboCop inspected seven new or changed Ruby files and corrected five formatting offenses.
- The Governance preparation endpoint and Access browser challenge were not verified together over HTTP. Access provider launch and callback are pending. Real provider sign-in and recipient key configuration were not verified.

Access verifier follow-up: the real encrypted and signed envelope was accepted for the
initiating browser at 59 seconds, refused for another browser, and refused at 60 and 61
seconds (1 run, 5 assertions). The test substituted only the remote JWKS client and used
ephemeral signing and recipient keys. The existing Google and Apple middleware shares
registration context and OAuth state slots within a provider's browser session. The
settings ceremony needs independent per-attempt state so concurrent tabs cannot overwrite
one another. Both existing provider callbacks use GET; Apple requests query mode and avoids
requiring a cross-site POST to carry the SameSite=Lax session cookie.

Access admission follow-up: `SettingsSocialLinkAdmissionOperation` sends the opaque
reference to the existing signed admission API, checks that the verified response identifies
the same flow, and takes the provider from that response. The operation test exercised matching
and mismatched flow IDs (1 run, 7 assertions). RuboCop corrected formatting in the two files.
The test substitutes the API client. The operation has yet to be connected to the Access browser
endpoint and provider launch.

Access callback isolation follow-up: the encrypted cookie codec isolated two OAuth states
in the same browser, refused a different browser and tampered ciphertext, and enforced
expiry at and above the deadline (1 run, 7 assertions). Scoped RuboCop corrected formatting
in the test. Cookie issuance, the OAuth strategy, and the database-backed callback claim
have yet to be connected and verified together.

Access candidate follow-up: the operation accepts a verified principal only for the admitted
provider, checks the signed result and matching flow, and constructs the fixed Base App return
from only the public ID and version. The operation test substitutes the Governance API client
(1 run, 4 assertions). The initial test used the unavailable `CGI.parse` helper on Ruby 4.
The rerun with `URI.decode_www_form` and scoped RuboCop both passed. Provider middleware
and the HTTP callback are pending integration.

Access receiver follow-up: the fixed handoff GET verifies the protected envelope against
the Access browser and renders a same-origin form. The controller test confirmed that the
GET refuses a copied handoff without the initiating browser and returns no-store and
no-referrer (1 run, 5 assertions). Scoped RuboCop and ERB lint passed. The POST remains
unavailable until it can start the provider without consuming the attempt prematurely.

Access OAuth phase follow-up: the settings phase isolates the OmniAuth session, writes
the encrypted state-specific cookie, and uses the existing callback registry with the
`settings_link` intent to claim a callback before token exchange. Ruby syntax and scoped
RuboCop passed. The dispatcher still needs to select these phases only after the initiating
browser and signed admission have been verified. No browser or provider test ran for the
new phases in this step.

Access OAuth dispatcher follow-up: the handoff POST selects the provider from signed
admission. The existing callback paths dispatch to the settings strategy when the request
has the matching encrypted cookie. The provider adapter supplies verified facts to the
candidate operation. The direct middleware test verifies the Google authorization
redirect, PKCE, nonce, separate session state and one-time database claim, substituting
CSRF and signed peer responses. Together with existing Google and Apple OAuth regression
tests it passed (7 runs, 81 assertions). The first runs exposed a deprecated Rails 8.2
exception alias and a test-double error, both corrected. Apple settings launch, callback
token exchange, cancellation and live end-to-end flows are pending verification.

Access cancellation follow-up: Google and Apple settings launches set PKCE, nonce and
a per-state cookie. The callback refuses a copied cookie from a different browser before
claiming state, submits cancellation once for the initiating browser, then refuses replay.
The candidate API was substituted. The middleware suite including existing OAuth tests
passed (8 runs, 97 assertions). The initial callback assertions exposed subsecond precision
in the fixture; the production admission deadline and fixture use seconds. The test does
not exercise a live provider token endpoint or the Base App commit.

Access start CSRF follow-up: the middleware requires both the exact Access Origin and a
valid Rails authenticity token before contacting the admission API. A same-origin Fetch
Metadata header alone cannot authorize the POST. The direct middleware regression used
the real verifier for tokenless and foreign-origin requests and proved neither reached
admission. The middleware and verifier tests passed (6 runs, 34 assertions). Scoped
RuboCop corrected formatting in the touched files. Positive browser form and live
provider tests are still pending.

Access form integration follow-up: the Rails GET renders a routable form and real
authenticity token. A second browser session received 422 with the copied token and
did not reach admission. The originating session reached admission once. The test
substitutes the signed handoff and admission peer, and uses actual Rails CSRF
verification and middleware routing (1 run, 6 assertions, scoped RuboCop clean).
Initial runs identified test syntax and a locale file missing from the disposable
copy. Both were corrected and the test rerun.

Base App form follow-up: start, preparation and completion explicitly require an exact
Base App Origin and Rails form token. The integration test refused tokenless POSTs on
all three routes, then used a rendered token to reach the required Step-Up redirect on
start. The provider-controller suite passed against the disposable PostgreSQL
environment (6 runs, 88 assertions). Scoped RuboCop passed on the controllers and
concern, and corrected an array comma in the test.

Base App preparation integration follow-up: a real form starts and persists an attempt;
another Rails browser with the same RP authentication cannot use its signed challenge.
The initiating browser submits its rendered token and receives a decryptable,
verifiably Base App-signed envelope carrying the expected flow ID, challenge ID and
encrypted reference. The attempt remains issued. The integration test substitutes
Step-Up evidence (covered separately), the Access JWKS dependency and the recipient
configuration. The controller suite passed (7 runs, 100 assertions); scoped RuboCop
corrected test formatting.

Base App completion integration follow-up: the real browser form commits exactly one
Google binding and one audit receipt when posted twice. The test uses the real exchange
operation with verified-claim fixtures and substitutes Step-Up evidence. It exposed that
a prefixed RP OIDC subject was returned where the Access API requires the raw Client ID.
The social exchange now normalizes the subject at the API boundary and finalization
accepts the exact RP subject for the actor. The completion, receipt recovery and two
social API cases passed (4 runs, 60 assertions). The broader credential API run
(20 runs, 207 assertions) had a missing `RpPasskeyEnrollment` in the disposable copy and
a separate passkey sign-count timestamp assertion failure. The latter's baseline was
not established in this run.

Two-provider Base App browser follow-up: one Client confirmed Google and Apple separately
through the real completion form, each submitted twice with one binding and receipt per
flow. With a verified email available, the same browser unlinked Google and retained the
active Apple binding and active RP session. The test supplies provider facts through the
exchange operation and substitutes Step-Up evidence. The expanded test passed (1 run,
51 assertions), and scoped RuboCop passed after method extraction. Live provider sign-in
remains pending and the link controls remain hidden.

Concurrent completion follow-up: two workers with distinct principal and RP PostgreSQL
connections both waited on the same Client row lock, then finalized one fresh Apple
attempt. Both returned completed and the database contained one binding and one receipt.
The finalizer tests passed (2 runs, 17 assertions), as did scoped RuboCop.

Base App completion refusal follow-up: the browser POST rejects a Google subject reserved
by another Client and rejects a candidate for an attempt whose Client gained a Google
binding after issuance. Both leave binding and audit counts unchanged, record a refused
attempt, and omit the subject from the response. The expanded two-provider browser test
passed (1 run, 79 assertions). The test uses verified-claim fixtures.

Unlink and re-link follow-up: a Google attempt issued before the browser unlinked Google
was refused when it later submitted that subject. A newly issued attempt confirmed the
same subject into a new binding row while preserving the earlier unlinked row. The real
forms and database writers passed (1 run, 117 assertions, scoped RuboCop clean). Provider
facts and Step-Up remained substituted.

Base App completion authority follow-up: a second browser with the same RP cookies
received 404; exact-deadline and one-second-late posts expired their attempts; and a
revoked RP session received 401. None wrote a binding or audit receipt. The first test
clock override also aged browser access and produced 401 before finalization; the rerun
substitutes only the finalizer's database clock and calls the real writer. The browser
suite passed (2 runs, 148 assertions) and scoped RuboCop passed.

Google callback verification follow-up: the real settings strategy exchanged a fixture
authorization code and PKCE verifier, fetched fixture tokeninfo and JWKS through the Faraday
test adapter, verified the signed ID token, and delivered the verified principal to the
candidate operation boundary. No provider or Governance network call was made. Initial runs
exposed the outbound test guard and a missing tokeninfo stub; the final middleware suite
passed (4 runs, 38 assertions) and scoped RuboCop passed.

Apple callback verification follow-up: a fixture OAuth token response and public signing key
exercise real Apple ID-token signature and nonce validation before candidate submission.
The first run refused a correct nonce because the enforcement module was prepended on both
the gem strategy and the app subclass. Removing the subclass duplicates keeps the initializer's
single validation for settings and existing sign-in. The callback, existing Apple middleware and
Apple verification contract tests passed (15 runs, 92 assertions); scoped RuboCop passed.
Live provider accounts and the deployment's signing and encryption keys remain unverified.

Recipient configuration check: a Governance development Rails runner returned
`social_link_recipient_key_present=false` for the Access recipient public PEM. Access
development did not boot in the default sandbox. The working disposable Access test
environment returned the same boolean for its private PEM. These are local observations,
not a check of any deployed credential store. No key values were printed and live provider
verification was not run. The [verification runbook](../docs/runbooks/base-app-social-link.md)
records both credential paths, key ownership and the required provider checks.

Provider verification refusal follow-up: both designated strategies reject a signed
ID token with a mismatched nonce. Once the browser and one-time callback state have been
verified, a provider verification error submits the same attempt with a terminal refused
outcome and no provider identity facts. The middleware tests use substituted provider
network endpoints and candidate submission (7 runs, 64 assertions). Scoped RuboCop
corrected a test formatting issue.

Terminal completion presentation follow-up: the bound Base App browser sees a generic
failure and a link to the clean provider page after a cancelled attempt. No confirmation
form is shown. This is an intermediate failure screen; the accepted contract still
calls for returning directly to the provider page. The browser suite passed (2 runs,
156 assertions). Scoped Ruby and ERB lint were run, with formatting corrections in the
test.

Direct provider return follow-up: cancelled and refused returns that match the initiating
browser now redirect to the clean provider URL. The provider page renders an inline generic
message from the latest recent attempt for its live RP session, browser and provider, with
no additional query value, form or transient notification. The Ruby suites passed (9 runs,
257 assertions), as did the component tests (5) and scoped RuboCop. Global `bun run check`
still stops at pre-existing formatting in `src/inertia/surface.ts`. Standalone typechecking
reports missing withdrawal modules in two unrelated existing test files.

Exposure control follow-up: each provider has a default-off feature flag checked by its
provider-page form and the start POST. In isolated tests, enabling Google exposes only
Google and an Apple POST remains unavailable. Step-Up, completion and unlink suites ran
with the isolated flag store. Scoped Rails and feature-registry checks passed (14 runs,
353 assertions). Component tests passed (6). Scoped RuboCop and formatting were run.
Global `bun run check` stops at the existing `src/inertia/surface.ts` formatting issue.
No deployed flag was changed and no live account verification was performed.

Concurrent unlink and link follow-up: PostgreSQL reported the link confirmation waiting
while unlink held the Client lock. After unlink committed, the pending confirmation
refused the released subject, leaving one unlink receipt and no effective Google binding.
The two operation suites passed (13 runs, 71 assertions) and scoped RuboCop passed.

Concurrent unlink and Passkey removal follow-up: PostgreSQL detected the Passkey writer
waiting on the Client lock while Google unlink held it. After unlink committed, removal
refused to delete the final usable Passkey and wrote no Passkey removal event. The first
run exposed an older `AuthMethodGuard` in the disposable copy. With the current policy
and inventory synchronized, the unlink suite passed (12 runs, 59 assertions), and
scoped RuboCop passed. No Passkey application code was changed for this verification.

Consolidated local regression run: Governance passed 47 tests and 560 assertions covering
identity uniqueness, identity models, registration start, credential inventory, withdrawal,
unlink, finalization, and both provider pages and their completion forms. Access passed
30 tests and 199 assertions covering the browser form, OAuth strategies, Apple token
contract, CSRF, handoff and signed-operation boundaries. Both runs used disposable
PostgreSQL and reported zero skips, failures and errors. Migration and rollback evidence
remains in the [uniqueness](2026-11-23-social-provider-uniqueness-J6Q2.md) and
[provider page](2026-11-23-base-app-social-provider-pages-Q8N4.md) records. These suites
do not establish sign-in with live provider accounts.

Multiple-tab OAuth follow-up: for each provider the same Access browser launched two
settings attempts, then returned to the later attempt first. The middleware held both
cookies, sent cancellation to the correct flow for each, preserved the existing
sign-in state, and refused cross-browser use and replay. The middleware suite passed
(7 runs, 90 assertions). Scoped RuboCop corrected test formatting.

Clean RP migration follow-up: an empty database on the disposable PostgreSQL instance
ran all 36 Base App RP migrations from the current worktree. Migration `20261123160101`
was rolled back and reapplied, with the attempt table checked after each step. The first
verification invocation used the wrong Rails migration connection and touched the
disposable catalog's primary database. The corrected invocation explicitly selected a
new empty migration database and verified its name before any migration. Both dedicated
databases were removed; the working tree and shared or deployment databases were not used
as migration targets.

Cross-repository wire follow-up: three separate isolated Rails runner processes executed
Access challenge issuance, Governance verification and encrypted response issuance, and
Access handoff verification. Each used its repository runtime origins and signing keyring;
the peer verification keys were passed as local test fixtures, and the recipient was
a disposable 3072-bit RSA pair. The final Access verifier accepted the original browser,
confirmed the flow and challenge references, and refused a different browser. All three
processes succeeded and the temporary exchange files were removed. This verifies wire
compatibility and configured local origins. Deployed JWKS fetch and actual browser/provider
network journeys were outside this runner exercise.

Account eligibility follow-up: a browser loaded a valid Google confirmation, then its
Client became ineligible for sign-in while ordinary RP page access was still allowed.
The confirmation POST returned 422, marked the attempt refused, and created no binding
or audit event. The browser suite passed (2 runs, 168 assertions) and scoped RuboCop
passed. The provider facts and initiation Step-Up are fixture inputs in this test.

RP session substitution follow-up: in the initiating browser, replacing only the
RP session cookie with another live session for the same Client still allowed the
provider page. Reposting the original confirmation with its valid CSRF token returned
422, preserving the candidate and writing no binding or audit event. The original
session cookie was restored and the disposable second session and binding removed.
The Rails browser suite passed (2 runs, 175 assertions), as did scoped RuboCop.

Access provider readiness follow-up: after signed admission identifies the provider,
the settings middleware checks the existing Access provider availability flag and
configured strategy. A disabled provider submits a terminal refusal and returns to
Base App without issuing an OAuth cookie or redirecting to the provider. The Access
middleware and real-form tests passed (9 runs, 101 assertions), as did scoped RuboCop.

Terminal confirmation POST follow-up: only a proven browser, RP session, result reference
and relevant version can carry a provider destination from a terminal refusal. The
browser follows a clean provider URL with a generic failure. A different RP session
still receives a local 422. Both browser and finalizer suites passed (4 runs, 207
assertions), as did scoped RuboCop.

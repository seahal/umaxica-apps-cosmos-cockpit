# Resolve the authentication-proof API description gap

Status: Open. Owner decision needed on error-format compatibility.

The Access-to-Governance endpoint `POST /api/v0/client-authentication-proof`
is routed on Base App and serves allowed operations for both credential
realms. Its caller authenticates with a PS256 request JWT in the JSON body.
The current success body is `{"response_jwt":"<signed response>"}`. Error
responses include `{"error":"invalid_request"}` at 400 and
`{"error":"temporarily_unavailable"}` at 429 or 503. An unacceptable
representation produces a bodyless 406. The route has no App OpenAPI entry.

`docs/reference/api-design-standards.md` and
`adr/api-error-format-problem-details.md` specify Problem Details for
`/api/v0` errors. Decide whether to document the existing internal format
as an explicit temporary exception or coordinate a Problem Details migration
with the Access caller. Preserve the signed request and response and realm
checks. Update the App source description and generated bundle once the
error contract is settled.

At Governance `346e1fb3bc011bbcfadab2b8a8e91072c3bd20a7` with unrelated
worktree changes, the controller and OpenAPI route suites ran 21 tests and
180 assertions with one failure. The only missing route was this endpoint.

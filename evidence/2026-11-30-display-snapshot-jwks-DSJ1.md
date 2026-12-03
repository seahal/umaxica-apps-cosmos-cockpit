# Display Snapshot JWKS verification

Superseded by the [shared-key typing audit](2026-11-30-display-snapshot-shared-key-DSJ2.md). This
file records the prior implementation, not the current key contract.

Governance HEAD `f5584d1eff0d723117353e2ea97db59dc0e215e8` and Access HEAD
`74fb23889174d30fb4ee2c61249a5975f142b777` were tested on the existing uncommitted hotfix worktrees.
No running deployment or secret configuration was changed.

Governance used process-local disposable 3072-bit RSA keysets and ran
`RAILS_ENV=test PARALLEL_WORKERS=1 bin/rails test --seed 29567` with the well-known JWKS, Tech
snapshot, snapshot codec, registry, Jump issuer JWKS, and Base Experience cutover test files. All 51
tests and 457 assertions passed. The public key and signed token use the same reserved kid. Ordinary
registry lookups do not resolve it, realm key reuse is refused at boot, and Com still has no public
JWKS route. Tech resolves a valid snapshot without database queries.

Access used the same test command and seed with the presentation integration, Base RP JWKS client,
App passkey settings and step-up, App Visa sign-in resolution, and registration email and TOTP
tests. All 47 tests and 317 assertions passed. The registration tests stub outbound JWKS HTTP only.
They verify the three App registration routes render, including passkey after a JWKS outage, and
observe reason-only fallback for malformed or disallowed snapshots and unknown kids. No token or key
material was recorded.

Targeted `bin/rubocop` passed for nine Governance files and eight Access files. `git diff --check`
passed in both worktrees. These were focused suites, not full application suites or cross-service
deployment tests.

Ran `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error` in both repositories. Access
passed with no warnings. Governance reported the same five existing weak-confidence warnings in
unchanged withdrawal, enrollment, social-link, and secret-resolution files. No new warning was
reported.

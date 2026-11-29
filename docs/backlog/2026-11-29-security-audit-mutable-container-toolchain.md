# Container builds execute mutable, independently selected toolchain inputs

- **ID:** SEC-2026-11-29-08
- **Title:** Base images and RubyGems/Bundler tooling are not locked to reviewed artifacts
- **Classification:** Security Technical Debt
- **Status:** Open
- **Severity:** Medium
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-15.2.4 (L3).
- NIST SP 800-218 SSDF 1.1, dependency and build-chain integrity practices.
- Existing actions/`curl | bash` findings are separate:
  `docs/backlog/2026-11-22-security-audit-ci-and-containerfile-supply-chain.md`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- Node, Bun, actionlint and Ruby bases use tags at `Containerfile:29,33,37,41,102,228`.
- `podman/psql-pub/Containerfile:3`, `podman/psql-sub/Containerfile:3`, `compose.yaml:8,287`
  likewise use tags. Only FakeCloud is digest-pinned at `compose.yaml:29-32`.
- `Containerfile:62-63,236-238` runs unversioned `gem update --system` and `gem install bundler`,
  although `Gemfile.lock:1561-1562` selects Bundler 4.0.24.
- `.github/dependabot.yml:72-88` covers the root Docker entry but not explicitly either nested
  PostgreSQL definition; `docs/operations/postgresql-version-tracking.md:14-21` is manual.

## Description

A rebuild after a tag moves, registry compromise or incompatible newest RubyGems/Bundler release can
execute and ship bytes different from those reviewed. No upstream compromise was observed.

## Root Cause

Version tags are treated as immutable, while the latest available RubyGems/Bundler tooling is
installed independently of the lockfile.

## Preconditions

A builder resolves a moved tag or newly published RubyGems/Bundler version, or an upstream registry
is compromised.

## Impact

Artifact provenance and reproducibility are lost; under the upstream-compromise precondition this
can become build-time or runtime code execution with the image's authority.

## Likelihood

Version drift is plausible on rebuild; malicious substitution is unverified and requires a separate
upstream event.

## Remediation

Pin deployable and copied-toolchain images by digest with version comments and automated updates.
Install the lockfile-selected Bundler explicitly and pin RubyGems where upgrade is necessary. Add
update coverage for nested PostgreSQL definitions while retaining compatibility checks.

## Acceptance Criteria

All runtime/build image references resolve to reviewed digests, `bundle --version` equals
`BUNDLED WITH`, repeated reviewed builds select identical inputs, and update automation discovers
every container definition.

## Regression Tests

- Static rejection of non-digest deployable `FROM` and runtime image references, with narrow
  reviewed exceptions only.
- Build-time Bundler-version assertion and toolchain inventory comparison across two builds.
- Validate Dependabot coverage for root and nested container definitions.

# Default production image build has a Ruby version conflict and no image gate

- **ID:** SEC-2026-11-29-07
- **Title:** The documented default container cannot satisfy the locked Ruby requirement
- **Classification:** Security Technical Debt
- **Status:** Open
- **Severity:** Medium
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-15.2.1 and v5.0.0-15.2.3.
- NIST SP 800-218 SSDF 1.1, build and release integrity practices.
- Related CI coverage:
  `docs/backlog/2026-11-22-security-audit-ci-and-containerfile-supply-chain.md`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `Containerfile:6` defaults to Ruby `4.0.9`, while `Gemfile:5`, `.ruby-version:1` and
  `Gemfile.lock:1558-1559` require `4.0.10`.
- `Containerfile:154-160` runs `bundle install` with the image interpreter.
- `docs/operations/development-container-targets.md:22-23` documents the default production build
  without a Ruby override.
- `.github/workflows/ci.yml:42-67` builds browser assets; neither that workflow nor
  `config/ci.rb:6-104` builds the final image.

## Description

A normal build without `--build-arg RUBY_VERSION=4.0.10` reaches Bundler with an interpreter that
does not satisfy the Gemfile. The documented default production image therefore cannot be produced
as written. This does not establish the state of any already deployed image.

## Root Cause

Ruby versions drifted across independent build definitions, and no final-image build/smoke gate
checks their composition.

## Preconditions

A release or developer builds the default target from the tracked Containerfile without an override.

## Impact

Release availability and the ability to reproduce security-reviewed production artifacts are lost.
No remote exploit is implied.

## Likelihood

Deterministic for the documented default build once it reaches dependency installation. No image was
built during this read-only audit.

## Remediation

Use one machine-checked Ruby version source for local, CI and container builds. Add CI that builds
the default final target without overrides and performs a non-root production boot/health smoke
test.

## Acceptance Criteria

All Ruby version declarations agree. A clean default final-target build succeeds, reports Ruby
4.0.10, runs as the intended UID and boots without development gems.

## Regression Tests

- Static assertion across `.ruby-version`, Gemfile, lockfile and Containerfile.
- Build the default final target with no version override.
- Smoke-test the resulting non-root image and its production dependency set.

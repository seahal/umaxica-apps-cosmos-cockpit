# CI does not use the reviewed `database_consistency` fork patch

- **ID:** SEC-2026-11-29-12
- **Title:** Historical schema-validation assurance depends on an ignored local fork
- **Classification:** Insufficient Verification
- **Status:** Open
- **Severity:** Medium
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-1.2.4 and v5.0.0-15.2.4.
- NIST SP 800-218 SSDF 1.1, repeatable verification and toolchain integrity.
- Related acceptance contract: `docs/backlog/2026-11-12-ci-static-checks-acceptance.md`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `.github/workflows/ci.yml:417-420` invokes `bundle exec database_consistency`.
- `Gemfile.lock:1247` selects ordinary RubyGems `database_consistency 3.1.2`.
- `app/models/operator_chronicle.rb:74-81` uses the custom validator.
- `evidence/2026-11-12-database-consistency-baseline-D8K2.md:642-659` says required checker changes
  lived in an ignored fork checkout.
- `patches/database-consistency-postgresql-validation-semantics.patch:1-213` contains the changes,
  but no Gemfile, CI, build or script reference applies it.
- The locally installed locked gem lacks `jsonb_text_uniqueness` support.

## Description

A fresh CI runner cannot be credited with the patched checker behavior used for the historical
zero-finding result. Depending on current schema state, the gate can report a KEEP finding or
encourage suppression; the historical result is not reproducible from tracked sources alone.

## Root Cause

Security-relevant checker behavior exists only as an unapplied patch and ignored local fork rather
than an exact reviewed dependency.

## Preconditions

Verification runs from a clean checkout/fresh bundle and relies on the historical checker result.

## Impact

Schema and database-integrity assurance can differ between local evidence and CI, allowing false
confidence or pressure to suppress a legitimate finding.

## Likelihood

Deterministic provenance gap on a clean runner; the exact checker outcome depends on current models
and schema and was not rerun by this audit.

## Remediation

Upstream the patch or source a reviewed fork by exact commit in Gemfile/lockfile. Keep checker
regression specs in executable CI. Do not apply mutable patches implicitly during builds.

## Acceptance Criteria

A clean checkout reproduces the custom validator's matching and mismatching results, checker specs
run in CI, and no ignored fork is needed to obtain the reviewed behavior.

## Regression Tests

- Fresh-bundle integration test for exact matching and mismatching custom-validator cases.
- Execute the patch's checker specs in CI.
- Reproduce the unconfigured project checker result without a vendored ignored checkout.

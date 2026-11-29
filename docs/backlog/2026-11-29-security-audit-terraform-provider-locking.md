# Terraform provider code is not locked or covered by update automation

- **ID:** SEC-2026-11-29-09
- **Title:** Provider initialization can select unreviewed executable code
- **Classification:** Security Technical Debt
- **Status:** Open
- **Severity:** Medium
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-15.2.4 (L3).
- NIST SP 800-218 SSDF 1.1, third-party component and build-chain practices.
- HashiCorp official
  [Dependency Lock File](https://developer.hashicorp.com/terraform/language/files/dependency-lock):
  lockfiles belong in version control so dependency changes receive code review.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `terraform/environments/development/providers.tf:24-32` and
  `terraform/environments/staging-development/providers.tf:7-15` permit any compatible AWS provider
  6.x release.
- `terraform/modules/object_storage/main.tf:7-15` and `terraform/modules/streaming/main.tf:13-21`
  repeat the broad constraint.
- No `.terraform.lock.hcl` exists under `terraform/`.
- `.github/dependabot.yml:5-106` has no Terraform ecosystem entry.
- `adr/fakecloud-podman-staging-environment.md:171-174` confirms Terraform remains unexecuted.

## Description

The first or a later `terraform init` can select provider code never reviewed with this
configuration. Initialization executes third-party code locally, and subsequent plan/apply can alter
infrastructure with the caller's authority.

## Root Cause

Broad provider constraints are not paired with committed dependency lockfiles, read-only
initialization or automated provider-update review.

## Preconditions

A developer or automation initializes Terraform and resolves a provider version not previously
reviewed. No initialization was performed in this audit.

## Impact

Build and infrastructure integrity depend on mutable provider selection rather than a reviewed,
checksummed artifact set.

## Likelihood

Deterministic version-selection exposure when initialization occurs; malicious provider code is not
alleged.

## Remediation

Commit dependency lockfiles for each root working directory with required platform hashes. Use
`terraform init -lockfile=readonly` in validation/CI and scoped provider update automation.

## Acceptance Criteria

Fresh read-only initialization succeeds without tracked changes, format/validation run against the
locked provider, updates create isolated reviewable diffs, and the existing two-consecutive-plans
check precedes any apply.

## Regression Tests

- Run `terraform init -lockfile=readonly` from a clean working directory.
- Run `terraform fmt -check` and `terraform validate` using the locked provider.
- Verify update automation proposes provider and lockfile changes together.

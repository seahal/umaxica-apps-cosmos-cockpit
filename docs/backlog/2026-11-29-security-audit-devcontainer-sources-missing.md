# Development/workspace image stages reference absent Dev Container sources

- **ID:** SEC-2026-11-29-13
- **Title:** Documented development isolation controls cannot be rebuilt from tracked sources
- **Classification:** Security Technical Debt
- **Status:** Open
- **Severity:** Low
- **Confidence:** Confirmed

## Standards and References

- OWASP ASVS 5.0.0: v5.0.0-15.2.3 and v5.0.0-15.2.5 (L3).
- NIST SP 800-218 SSDF 1.1, repeatable build and development-environment practices.
- Related development boundary: `docs/backlog/2026-11-18-development-ingress-and-diagnostics.md`.

## Evidence

Audit target: commit `0ba421dae9c60a5dceb0a88b067ee726deac654d` plus uncommitted changes.

- `Containerfile:433-439` copies three required files from `.devcontainer/`.
- `.devcontainer/` is empty in the worktree and HEAD; the three sources and
  `.devcontainer/devcontainer.json` are absent.
- `terraform/environments/development/providers.tf:13-16` and
  `docs/operations/development-container-targets.md:38-39` still rely on that configuration.
- `docs/operations/development-container-targets.md:13-24` documents development/workspace builds.

## Description

Building either development target from tracked sources fails at the `COPY` instructions. The
remote-access and development isolation controls described in documentation therefore cannot be
rebuilt or verified from this repository state. The production-only dependency graph is unaffected.

## Root Cause

Dev Container sources were removed without retiring or updating dependent build stages and
operational contracts.

## Preconditions

A developer or CI job builds `development` or `workspace` from a clean checkout.

## Impact

Development build availability and assurance over the intended access/isolation boundary are lost;
stale documentation can lead operators to rely on nonexistent controls.

## Likelihood

Deterministic for those targets. No image was built during this audit.

## Remediation

Restore the reviewed sources/configuration or remove obsolete stages and references and declare the
supported host-native topology. Do not retain security controls only through nonexistent files.

## Acceptance Criteria

Both targets build from a clean checkout, any restored Dev Container configuration validates and
remote access remains opt-in; alternatively no supported build/runbook references `.devcontainer/`.

## Regression Tests

- Build `development` and `workspace` from clean sources.
- Validate restored configuration and opt-in remote-access profile.
- If host-native development is canonical, statically verify no remaining required Dev Container
  reference.

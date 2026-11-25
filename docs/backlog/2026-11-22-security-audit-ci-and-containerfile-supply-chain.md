# CI and `Containerfile` supply-chain and security test-coverage blind spots

Status: open (Medium finding from 2026-11-22 security audit).
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-18-build-dependencies-and-ci-controls.md`](2026-11-18-build-dependencies-and-ci-controls.md).

## Affected locations

- `.github/workflows/ci.yml:24`, `37`, `41`, `51`, `54`, `57`, `80`, `88`, `105`, `113`, `126`,
  `402`, `421`, `685`, `717`, `721`, `752`, `785`
- `.github/workflows/codeql.yml:39`, `44`, `50`
- `.github/workflows/dependencyreview.yml:20`, `24`
- `Containerfile:314`

## Observations

1. **Excluded production gems in CI**: `.github/workflows/ci.yml:24` sets
   `BUNDLE_WITHOUT: development:production`, excluding `mission_control-jobs` (`Gemfile:269`) and
   `rack-timeout` (`Gemfile:20`) from `test-rails` and Brakeman. Because `config/routes/mission.rb:16`
   guards mounting with `if defined?(MissionControl::Jobs::Engine)`, Mission Control Jobs routing
   and auth are never exercised in CI.
2. **Mutable GitHub Actions tags**: All workflows pin actions by mutable version tags (`@v4`,
   `@v6`, etc.) rather than immutable 40-character commit SHAs, including jobs with
   `security-events: write` and `pull-requests: write`.
3. **Unverified `curl | bash` in `Containerfile`**: Line 314 runs
   `curl -1sLf "https://dl.cloudsmith.io/public/evilmartians/lefthook/setup.deb.sh" | bash` in the
   development image stage without checksum or signature verification.

## Recommended remediation

- Pin GitHub Actions to full 40-char commit SHAs (with version comments).
- Exercise `mission_control-jobs` and `rack-timeout` in CI test and Brakeman passes.
- Replace `Containerfile:314` `curl | bash` with a pinned APT keyring/repo entry (matching lines
  246-249 and 315-318) or a checksum-verified binary install.

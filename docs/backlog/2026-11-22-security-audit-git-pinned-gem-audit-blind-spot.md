# Caution: Git-pinned and pre-release gems weaken `bundler-audit` coverage and bypass `cooldown: 3`

Status: open (Medium finding / caution note from 2026-11-22 security audit).
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-18-build-dependencies-and-ci-controls.md`](2026-11-18-build-dependencies-and-ci-controls.md).

## Affected locations

- `Gemfile:3`, `12`, `14`, `143-147`
- `Gemfile.lock:2-4`, `22-23`, `31-35`, `110`

## Observation

- `rails` (`8.2.0.alpha`, `github: "rails/rails", branch: "main"`), `propshaft`
  (`github: "rails/propshaft"`), and `flipper` / `flipper-active_record` / `flipper-ui`
  (`github: "flippercloud/flipper", branch: "main"`) pull from Git rather than RubyGems.
- `bundler-audit` matches advisories by `Gem::Version` rather than Git commit ancestry, so
  `8.2.0.alpha` sorts above `8.1.x` and can hide Rails CVEs patched after the pinned commit.
- `github:` sources bypass `source "https://rubygems.org", cooldown: 3` (`Gemfile:3`), and
  several security-critical gems (`jwt`, `webauthn`, `openid_connect`, `action_policy`, `rack`,
  `puma`, `faraday`, `svix`, `shrine`, `sentry-ruby`) carry no version constraints in `Gemfile`.

## Recommended remediation

Return `rails`, `propshaft`, and `flipper*` to released RubyGems versions when compatible releases
exist; until then, pin exact `ref:` commit SHAs, track upstream advisories manually against commit
dates, and add pessimistic (`~>`) version constraints for security-critical gems.

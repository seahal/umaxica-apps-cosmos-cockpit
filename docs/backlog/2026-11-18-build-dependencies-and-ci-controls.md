# Build dependencies, runtime support and CI enforcement

**Build-time advisory.** The audit's `bun audit` reported one high-severity ReDoS advisory for
`picomatch@4.0.7`. Vite, Vitest, Knip and other tooling depend on it. The affected argument is a
glob pattern. The review found no normal Rails request path that supplies this argument. Build
configuration and changes submitted through pull requests are the relevant input boundaries. The
advisory listed no patched version at review time. Recheck the advisory and lockfile before
selecting an update or other mitigation. [Locked dependency](../../bun.lock#L703),
[build tools](../../package.json),
[GHSA-fc5q-39xc-vjpf](https://github.com/advisories/GHSA-fc5q-39xc-vjpf).

**Support and scan coverage.** The reviewed configuration selected Ruby 4.0.9, Node 26.13.1 and Bun
1.4.0. At review time Ruby 4.0 was under normal maintenance and Node 26 was LTS. Rails was
`8.2.0.alpha` pinned to Git commit `fec707f56360ce14b1a3c24b4be5e8f3bc84e12f`. Flipper and Propshaft
also had Git pins. A later review of a Rails advisory needs to compare its upstream fix with the
pinned commit and check the affected feature's use. A gem version scan alone does not establish
patch coverage for a Git checkout. [Ruby version](../../.ruby-version),
[Git sources](../../Gemfile.lock#L1),
[Ruby maintenance](https://www.ruby-lang.org/en/downloads/branches/),
[Node release schedule](https://github.com/nodejs/Release#release-schedule),
[existing Node backlog](2026-11-12-node-lts-26.md).

**CI decisions.** The workflows configure Brakeman, Gitleaks, CodeQL, dependency review and Ruby and
JS dependency audits. Some action references are version tags. Local execution of the dependency
audits does not establish whether branch protection requires those jobs, who can access uploaded
reports or whether a deployment consumes the checked artifact. If this work is selected, compare the
workflow permissions, action references, job artifacts and required checks with the release owner's
settings. The audit found no specific credential disclosure in CI.
[CI workflow](../../.github/workflows/ci.yml#L74), [CodeQL](../../.github/workflows/codeql.yml),
[dependency review](../../.github/workflows/dependencyreview.yml),
[existing CI backlog](2026-11-12-ci-static-checks-acceptance.md),
[Puma runtime advisories](2026-11-18-puma-http-server-advisories.md).

# `config/puma.rb` hardcodes `0.0.0.0` bind address, ignoring `BINDING=127.0.0.1`

Status: open (Medium finding from 2026-11-22 security audit).
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-18-development-ingress-and-diagnostics.md`](2026-11-18-development-ingress-and-diagnostics.md),
[`docs/operations/development-host-port-exposure.md`](../operations/development-host-port-exposure.md).

## Affected locations

- `config/puma.rb:45`
- `.envrc:10` (`BINDING=127.0.0.1`), `Procfile.dev:1`, `config/environments/development.rb:27`

## Observation

`config/puma.rb:45` hardcodes `bind "tcp://0.0.0.0:#{ENV.fetch("PORT", 3000)}"` and ignores
`ENV["BINDING"]`.

## Risk

When Puma is started via `bundle exec puma -C config/puma.rb` on a host-native development machine
(where `consider_all_requests_local = true`, `InertiaRails::Devtools.config.enabled = true`, and
diagnostic dashboards are mounted), the server listens on all LAN interfaces. Any peer on the same
network can spoof an allowed `Host` header (for example `base.app.localhost:3020`) and bypass
Cloudflare Access.

## Recommended remediation

Bind using `ENV.fetch("BINDING")` (set to `127.0.0.1` in local development and `0.0.0.0`
explicitly in container/production environments) and remove the fallback port default.

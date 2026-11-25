# Assess the Puma 8.0.2 advisories at the HTTP listener

**Dependency finding.** At the audited revision, `bin/bundler-audit check` reported seven Puma
advisories. The local Ruby advisory database matched upstream commit
`cad74bbe85c643bb9456450f357d6288c9ded2f8`. The application locks Puma 8.0.2, configures a TCP
listener and selects Puma as the runtime image command. Puma 8.0.3 contains the upstream fixes. The
repo's production boot guard and any actual upstream proxy both matter to operational impact.
[Lockfile](../../Gemfile.lock#L761), [listener](../../config/puma.rb#L34),
[image command](../../Containerfile#L218),
[upstream fixes](https://github.com/puma/puma/releases/tag/v8.0.3).

| Upstream advisory                        | Applicability at this revision                                                                                                                                                                                                               |
| ---------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| GHSA-m5xw-3hrw-qcmf, GHSA-xw3h-pgr9-3vg7 | Reactor timeout and response handling take place in the HTTP listener before Rails authentication or rate limiting. The effect of proxy buffering and timeouts on client reach was not measured.                                             |
| GHSA-jm4r-w4xx-qxw7, GHSA-rf6g-xhmp-gm7v | Shutdown with requests in flight and accepting connections under file-descriptor exhaustion are server lifecycle paths. The audit did not observe shutdown delay or resource exhaustion.                                                     |
| GHSA-x646-wp7c-h9mg                      | Applies to TLS or sufficiently large file responses. The configured origin listener is TCP behind an intended TLS terminator. An avatar fallback uses a fixed file. The review did not demonstrate a qualifying response on a deployed path. |
| GHSA-r885-m39c-939g, GHSA-86xc-wrr9-xmmq | These depend on Puma TLS cipher configuration or a TLS control server accessed by `pumactl`. The review found neither configuration in the repository.                                                                                       |

**Decision for the runtime owner.** Prioritize the update according to which environments run this
listener and what the proxy forwards. If an update is selected, verify the resolved gem, normal
serving and shutdown, and rerun the advisory check. No traffic or exhaustion test was performed.

## 2026-11-20 review follow-up

Static review of `e616456d9cda9fbe525b602c53b429a3595d0f72` with local changes. Deployment reachability, runtime exploitation and remediation were unverified.

### Puma 8.0.2 security fixes

Medium priority. The audited lockfile pins Puma 8.0.2. Update to a supported patched version. Version 8.0.3 fixes the cited connection timeout advisory on the 8.0 branch. Difficulty is low to medium when affected traffic can reach Puma. [Gemfile.lock](../../Gemfile.lock). [Upstream advisory](https://github.com/puma/puma/security/advisories/GHSA-m5xw-3hrw-qcmf).

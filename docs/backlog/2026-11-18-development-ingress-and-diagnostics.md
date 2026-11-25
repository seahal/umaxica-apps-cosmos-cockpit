# Development ingress, debug pages and operator dashboards

**Conditional exposure.** Anyone admitted to the development Rails host can receive detailed
exception pages and route information. Development explicitly enables this behavior. Cloudflare
Access is the documented admission control. The audit did not inspect its live applications,
identity policies or origin firewall.
[Development errors](../../config/environments/development.rb#L21),
[host setup](../../README.md#L145).

| Boundary                   | What the audit established                                                                                                                                                                                                                                                                               | What still determines exposure                                                                                                                                                                       |
| -------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Host listeners             | The development setup uses loopback for Rails (3020) and Vite (3026). Compose binds PostgreSQL (15432/15433), Valkey (16379–16381) and FakeCloud (14566) to IPv4 loopback. The connector starts by default in the reviewed working tree and binds its metrics listener to loopback inside its container. | Published tunnel routes, alternate listeners, host-level forwarding and Access policies. A loopback binding alone does not describe who can enter through a tunnel.                                  |
| Operator dashboards        | Mission Control Jobs and Flipper have dedicated host routes. Blazer, PgHero, Swagger/OpenAPI and Coverband depend on development gems. The audit inspected the development middleware stack for Swagger and OpenAPI and found Basic Auth ahead of each serving middleware.                               | Whether each hostname is published, who may access it, which diagnostic services are enabled and whether local overrides replace the tracked development credentials for Flipper, Blazer and PgHero. |
| Infrastructure and staging | The runtime container declares port 8080. The production boot guard raises before the application starts. The staging-development Terraform uses a FakeCloud provider.                                                                                                                                   | An image port declaration does not establish an internet listener. The audit did not establish public access to a DB, Valkey, SSH, metrics, storage or a staging system.                             |

Sources include [Compose](../../compose.yaml),
[development host port inventory](../operations/development-host-port-exposure.md),
[operator mounts](../../config/routes.rb#L11),
[Basic Auth settings for Flipper](../../config/routes/flipper.rb),
[tracked development settings](../../.envrc#L175), [runtime listener](../../Containerfile#L218),
[production boot guard](../../config/application.rb#L18) and
[staging-development provider](../../terraform/environments/staging-development/providers.tf).

**Decisions for the environment owner.** Decide which audiences need detailed error pages and each
dashboard. Compare the actual listeners, published hostnames, Access rules and credential
provisioning against that list. The general private-origin document describes an older container
topology, while the reviewed Compose file and host-port guide describe host-native Rails. Record
which topology each deployment uses when assessing reachability.
[Private-origin document](../operations/cloudflare-private-origin.md),
[Vite credential-file finding](2026-11-18-vite-development-secret-files.md).

## 2026-11-20 review follow-up

Static review of `e616456d9cda9fbe525b602c53b429a3595d0f72` with local changes. Deployment reachability, runtime exploitation and remediation were unverified.

### Fixed Flipper credentials

High priority when the dashboard is reachable outside the trusted operator boundary. Tracked development defaults can authorize feature flag changes when effective. Difficulty is low under those conditions. Provision unique credentials and rotate previously effective defaults. Ingress policy and overrides were unverified. [flipper.rb](../../config/routes/flipper.rb).

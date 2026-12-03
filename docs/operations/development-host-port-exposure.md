# Development Host Port Exposure

Rails and Vite run on the host. Podman Compose runs PostgreSQL, Valkey and FakeCloud. All published
ports are on IPv4 loopback.

| Service                       | Host ports          |
| ----------------------------- | ------------------- |
| Rails                         | 3020                |
| Vite                          | 3026                |
| PostgreSQL writer and replica | 15432, 15433        |
| Valkey                        | 16379, 16380, 16381 |
| FakeCloud                     | 14566               |

Rails tests use the primary socket in `tmp/pg`. Within Compose, services use DNS names and container
ports. Host port publications must explicitly bind to loopback, as checked by
`test/tooling/compose_host_port_exposure_test.rb`.

The `cloudflare-tunnel` service starts with the rest of the stack on a plain `podman compose up -d`.
It reaches Rails via pasta's mapped host loopback, publishes no host ports and uses
`CLOUDFLARED_TOKEN` from local settings.

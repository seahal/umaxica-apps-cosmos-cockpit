# Cloudflare Access in front of the Cloudflare Tunnel

## 2026-11-21 owner instruction

Security risk: high. Do this first. Until it is done, anyone on the internet who learns a tunnel hostname can reach the development application, including its sign-in and admin surfaces.

The owner instructed on 2026-11-21 that every hostname this application exposes through Cloudflare Tunnel must sit behind Cloudflare Access. Today the tunnel publishes the development application to the internet with no access control at the edge.

Done when:

- Each tunnel public hostname has a Cloudflare Access application with an allow policy limited to the owner, such as a specific email identity or a service token for automation.
- Requests without a valid Access session are refused at the Cloudflare edge before they reach the tunnel.
- Endpoints that external parties must call, such as OIDC callbacks and provider webhooks, are listed. Any bypass policy is scoped to exact paths and justified in this entry.
- Tunnel credentials stay in `.envrc.credential` only, following the existing direnv credential policy.

# Base RP boundaries with Visa and Auth

Open investigation. Based on the 2026-11-21 source review of Governance at
`29587eb1dd21ac3e400a1cefdc1da4b4b0abfff7` with local changes. Deployment reachability
and runtime behavior require confirmation unless an observation is stated below.

## Who

Base App and Org users, Visa or Access as issuer, and Auth as ceremony owner.

## What

Login and logout flows, issuer keys, on-demand session refresh and Auth-owned credential or step-up ceremonies cross service boundaries.

## Where

- [base_fapi_visa_client.rb](../../app/adapters/base_fapi_visa_client.rb)
- [base_rp_session_refresh_operation.rb](../../app/operations/base_rp_session_refresh_operation.rb)
- [oidc_rp_logout_launcher.rb](../../app/controllers/concerns/oidc_rp_logout_launcher.rb)
- [op-auth-rp-authentication-responsibility-separation.md](../../adr/op-auth-rp-authentication-responsibility-separation.md)

## When

During protocol transitions, key retrieval, or refresh after the local Visa validity deadline.

## Why

Relay cleanup can obscure genuine dependencies. Current protected owner actions can refuse when required proof is unavailable.

## How to investigate

Map actual requests, browser redirects and incoming notifications. Verify refresh timing, revocation and failure behavior. Reconcile credential and step-up ownership with current deployment.

[Base RP boundary investigation index](2026-11-21-base-rp-boundary-index.md)

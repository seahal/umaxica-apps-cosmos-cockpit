# Tech capability checks into Base Org

Open investigation. Based on the 2026-11-21 source review of Governance at
`29587eb1dd21ac3e400a1cefdc1da4b4b0abfff7` with local changes. Deployment reachability
and runtime behavior require confirmation unless an observation is stated below.

## Who

Tech RP users and the Base Org capability decision owner.

## What

Tech sends a capability check to a Governance Base Org API. The explicit Tech profile crosses a surface boundary.

## Where

- [tech_capability_client.rb](../../app/adapters/tech_capability_client.rb)
- [tech_remote_access_policy.rb](../../app/policies/tech_remote_access_policy.rb)
- [tech_capability_checks_controller.rb](../../app/controllers/base/org/api/v0/tech_capability_checks_controller.rb)

## When

When Tech authorizes protected access.

## Why

Grouping this with Base page self-calls could erase a separate session and authority boundary. Runtime topology was not verified.

## How to investigate

Establish cell placement, owner and cross-surface caller requirements. Check that expired, revoked and wrong-surface sessions are refused before evaluating transport changes.

[Base RP boundary investigation index](2026-11-21-base-rp-boundary-index.md)

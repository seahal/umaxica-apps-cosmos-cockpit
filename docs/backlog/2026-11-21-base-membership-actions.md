# Organization membership reads and decisions

Open investigation. Based on the 2026-11-21 source review of Governance at
`29587eb1dd21ac3e400a1cefdc1da4b4b0abfff7` with local changes. Deployment reachability
and runtime behavior require confirmation unless an observation is stated below.

## Who

Base App clients and Base Org operators with organization access.

## What

Membership lists, details, and App policy decisions relay to the same surface. Existing unsupported writes have their own behavior.

## Where

- [memberships_controller.rb](../../app/controllers/base/app/organizations/memberships_controller.rb)
- [memberships_controller.rb](../../app/controllers/base/org/organizations/memberships_controller.rb)
- [directory_controller.rb](../../app/controllers/base/app/api/v0/membership/directory_controller.rb)

## When

On membership views and App action requests.

## Why

An HTTP round trip is required even for local policy decisions. Moving the decision could change pagination, organization scoping, or what is disclosed on refusal.

## How to investigate

Inventory routed actions and supported outcomes. Check active, expired and revoked memberships. Compare scoped reads and action decisions using the verified principal, including forbidden and missing records.

[Base RP boundary investigation index](2026-11-21-base-rp-boundary-index.md)

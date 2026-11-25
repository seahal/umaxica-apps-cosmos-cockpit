# Account and organization directory self-calls

Open investigation. Based on the 2026-11-21 source review of Governance at
`29587eb1dd21ac3e400a1cefdc1da4b4b0abfff7` with local changes. Deployment reachability
and runtime behavior require confirmation unless an observation is stated below.

## Who

Signed-in Base App clients and Base Org operators.

## What

Account and organization lists and details relay to the Membership API, whose receiver calls `BaseSwitcherAuthority`. Membership actions are tracked separately.

## Where

- [accounts_controller.rb](../../app/controllers/base/app/accounts_controller.rb)
- [organizations_controller.rb](../../app/controllers/base/org/organizations_controller.rb)
- [directory_controller.rb](../../app/controllers/base/app/api/v0/membership/directory_controller.rb)

## When

After authentication and context selection, on directory GETs.

## Why

Development logs previously showed both App lists returning 503 after about two seconds. A connection timeout is consistent with the timing, but the running process destination and exception were unverified. Directory results are derived from switchable tuples, so Avatar eligibility can affect visibility.

## How to investigate

Trace the effective destination and failure with a sanitized request correlation. Determine whether the UI promises membership or switchability. Compare a local read with current results for empty scopes, absent Avatar candidates, and cross-realm IDs.

[Base RP boundary investigation index](2026-11-21-base-rp-boundary-index.md)

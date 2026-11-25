# Identity standing page self-calls

Open investigation. Based on the 2026-11-21 source review of Governance at
`29587eb1dd21ac3e400a1cefdc1da4b4b0abfff7` with local changes. Deployment reachability
and runtime behavior require confirmation unless an observation is stated below.

## Who

Signed-in Base App clients and Base Org operators viewing their own standing.

## What

The Identity landing page renders locally. Standing forwards browser parameters and display context to an API that calls `AccountStandingResolver` and builds the page response.

## Where

- [identities_controller.rb](../../app/controllers/base/app/identities_controller.rb)
- [org_owner_page_relay.rb](../../app/controllers/concerns/org_owner_page_relay.rb)
- [standings_controller.rb](../../app/controllers/base/app/api/v0/identity/standings_controller.rb)
- [standings_controller.rb](../../app/controllers/base/org/api/v0/identity/standings_controller.rb)

## When

When opening the standing page from Identity.

## Why

Local Enforcement data becomes unavailable when the relay fails. The receiver also owns presentation details that the browser controller could assemble.

## How to investigate

Compare App and Org standing policies, visible decisions, and response formats. Confirm data ownership. Keep Access-owned proof and credential ceremonies out of this local-read decision.

[Base RP boundary investigation index](2026-11-21-base-rp-boundary-index.md)

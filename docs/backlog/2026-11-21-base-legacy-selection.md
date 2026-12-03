# Legacy Switcher and Identity Selection HTTP branches

Open investigation. Based on the 2026-11-21 source review of Governance at
`29587eb1dd21ac3e400a1cefdc1da4b4b0abfff7` with local changes. Deployment reachability
and runtime behavior require confirmation unless an observation is stated below.

## Who

Base App and Org users and maintainers of shared RP authentication.

## What

Current Base RP sessions resolve selection locally. Switcher fallback and shared Identity Selection HTTP code remain in source.

## Where

- [switchers_controller.rb](../../app/controllers/base/app/switchers_controller.rb)
- [switchers_controller.rb](../../app/controllers/base/org/switchers_controller.rb)
- [browser_rp_authentication.rb](../../app/controllers/concerns/browser_rp_authentication.rb)
- [selections_controller.rb](../../app/controllers/base/app/api/v0/identity/selections_controller.rb)

## When

When the relevant local RP session branch does not match, if the fallback is reachable.

## Why

Old paths make it harder to tell which session owns selection. Static inspection did not establish runtime use of the fallback or every route consumer.

## How to investigate

Map reachable runtime configurations and API consumers. Verify App and Org local selection, missing and invalid sessions, and expected refusal behavior before classifying any path as unused.

[Base RP boundary investigation index](2026-11-21-base-rp-boundary-index.md)
